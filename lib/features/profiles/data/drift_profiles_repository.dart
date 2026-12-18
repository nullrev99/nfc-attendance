import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/database/db_error_mapper.dart';
import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import '../domain/profile_entity.dart';
import '../domain/profiles_repository.dart';

final Provider<ProfilesRepository> profilesRepositoryProvider =
    Provider<ProfilesRepository>((ref) {
      return DriftProfilesRepository(ref.watch(appDatabaseProvider));
    });

/// Drift-backed profile isolation, selection, and safe lifecycle operations.
final class DriftProfilesRepository implements ProfilesRepository {
  DriftProfilesRepository(this._db);

  final AppDatabase _db;

  @override
  Stream<List<ProfileEntity>> watchProfiles({bool includeInactive = false}) {
    final SimpleSelectStatement<$ProfilesTable, Profile> query = _db.select(
      _db.profiles,
    )..orderBy([($ProfilesTable p) => OrderingTerm.asc(p.name)]);
    if (!includeInactive) {
      query.where(($ProfilesTable p) => p.isActive.equals(true));
    }
    return query.watch().map(
      (List<Profile> rows) => rows.map(_mapProfile).toList(growable: false),
    );
  }

  @override
  Stream<ProfileEntity?> watchActiveProfile() {
    final Stream<List<Profile>> profilesStream =
        (_db.select(_db.profiles)
              ..where(($ProfilesTable p) => p.isActive.equals(true))
              ..orderBy([($ProfilesTable p) => OrderingTerm.asc(p.id)]))
            .watch();
    final Stream<int?> selectedIdStream =
        (_db.select(_db.appSettings)..where(
              ($AppSettingsTable s) =>
                  s.key.equals(SettingKeys.activeProfileId),
            ))
            .watchSingleOrNull()
            .map((AppSetting? row) => int.tryParse(row?.value ?? ''));

    return Stream<ProfileEntity?>.multi((
      MultiStreamController<ProfileEntity?> controller,
    ) {
      List<Profile>? profiles;
      int? selectedId;
      bool hasSelection = false;

      void emitIfReady() {
        if (profiles == null || !hasSelection || controller.isClosed) return;
        if (profiles!.isEmpty) {
          controller.add(null);
          return;
        }

        final Profile selected = profiles!.firstWhere(
          (Profile profile) => profile.id == selectedId,
          orElse: () => profiles!.first,
        );
        controller.add(_mapProfile(selected));
        if (selected.id != selectedId) {
          unawaited(_persistFallback(controller, selected.id));
        }
      }

      final StreamSubscription<List<Profile>> profilesSubscription =
          profilesStream.listen((List<Profile> value) {
            profiles = value;
            emitIfReady();
          }, onError: controller.addError);
      final StreamSubscription<int?> selectionSubscription = selectedIdStream
          .listen((int? value) {
            selectedId = value;
            hasSelection = true;
            emitIfReady();
          }, onError: controller.addError);

      controller.onCancel = () async {
        await profilesSubscription.cancel();
        await selectionSubscription.cancel();
      };
    });
  }

  @override
  Future<Result<int>> createProfile(String rawName) {
    final String name = _cleanName(rawName);
    final Failure? invalid = _validateName(name);
    if (invalid != null) return Future<Result<int>>.value(Failed<int>(invalid));

    return runGuarded(() async {
      return _db.transaction(() async {
        await _ensureUniqueName(name);
        final int id = await _db
            .into(_db.profiles)
            .insert(ProfilesCompanion.insert(name: name));
        final int activeCount = await _countActiveProfiles();
        if (activeCount == 1) {
          final Profile? active =
              await (_db.select(_db.profiles)
                    ..where(($ProfilesTable p) => p.isActive.equals(true))
                    ..limit(1))
                  .getSingleOrNull();
          if (active != null && active.id == id) {
            await _writeActiveProfileId(id);
          }
        }
        return id;
      });
    }, onError: _mapError);
  }

  @override
  Future<Result<void>> renameProfile({
    required int profileId,
    required String name,
  }) {
    final String cleanName = _cleanName(name);
    final Failure? invalid = _validateName(cleanName);
    if (invalid != null) {
      return Future<Result<void>>.value(Failed<void>(invalid));
    }

    return runGuarded(() async {
      await _db.transaction(() async {
        await _requireProfile(profileId);
        await _ensureUniqueName(cleanName, excludingId: profileId);
        await (_db.update(_db.profiles)
              ..where(($ProfilesTable p) => p.id.equals(profileId)))
            .write(ProfilesCompanion(name: Value(cleanName)));
      });
    }, onError: _mapError);
  }

  @override
  Future<Result<void>> setProfileActive({
    required int profileId,
    required bool isActive,
  }) {
    return runGuarded(() async {
      await _db.transaction(() async {
        final Profile profile = await _requireProfile(profileId);
        if (!isActive && profile.isActive) {
          final int activeCount = await _countActiveProfiles();
          if (activeCount <= 1) {
            throw const DatabaseFailure(
              'حداقل یک پروفایل باید فعال بماند. ابتدا پروفایل دیگری را فعال کنید.',
            );
          }
        }

        await (_db.update(_db.profiles)
              ..where(($ProfilesTable p) => p.id.equals(profileId)))
            .write(ProfilesCompanion(isActive: Value(isActive)));

        if (!isActive && await _readActiveProfileId() == profileId) {
          final Profile? fallback =
              await (_db.select(_db.profiles)
                    ..where(
                      ($ProfilesTable p) =>
                          p.isActive.equals(true) &
                          p.id.equals(profileId).not(),
                    )
                    ..orderBy([($ProfilesTable p) => OrderingTerm.asc(p.id)])
                    ..limit(1))
                  .getSingleOrNull();
          if (fallback == null) {
            throw const DatabaseFailure('پروفایل فعال جایگزینی یافت نشد.');
          }
          await _writeActiveProfileId(fallback.id);
        }
      });
    }, onError: _mapError);
  }

  @override
  Future<Result<void>> selectProfile(int profileId) {
    return runGuarded(() async {
      await _db.transaction(() async {
        final Profile profile = await _requireProfile(profileId);
        if (!profile.isActive) {
          throw const DatabaseFailure(
            'پروفایل غیرفعال را نمی‌توان انتخاب کرد.',
          );
        }
        await _writeActiveProfileId(profileId);
      });
    }, onError: _mapError);
  }

  @override
  Future<Result<void>> deleteProfile(int profileId) {
    return runGuarded(() async {
      await _db.transaction(() async {
        final Profile profile = await _requireProfile(profileId);
        final List<Profile> allProfiles = await _db.select(_db.profiles).get();
        if (allProfiles.length <= 1) {
          throw const DatabaseFailure('آخرین پروفایل را نمی‌توان حذف کرد.');
        }
        if (profile.isActive && await _countActiveProfiles() <= 1) {
          throw const DatabaseFailure(
            'پروفایل فعال تنها را نمی‌توان حذف کرد. ابتدا پروفایل دیگری را فعال کنید.',
          );
        }

        final int? selectedId = await _readActiveProfileId();
        int? fallbackId;
        if (selectedId == profileId) {
          final Profile? fallback =
              await (_db.select(_db.profiles)
                    ..where(
                      ($ProfilesTable p) =>
                          p.isActive.equals(true) &
                          p.id.equals(profileId).not(),
                    )
                    ..orderBy([($ProfilesTable p) => OrderingTerm.asc(p.id)])
                    ..limit(1))
                  .getSingleOrNull();
          if (fallback == null) {
            throw const DatabaseFailure('پروفایل فعال جایگزینی یافت نشد.');
          }
          fallbackId = fallback.id;
        }

        await (_db.delete(
          _db.profiles,
        )..where(($ProfilesTable p) => p.id.equals(profileId))).go();
        if (fallbackId != null) {
          await _writeActiveProfileId(fallbackId);
        }
      });
    }, onError: _mapError);
  }

  Future<void> _persistFallback(
    MultiStreamController<ProfileEntity?> controller,
    int profileId,
  ) async {
    final Result<void> result = await selectProfile(profileId);
    if (result case Failed<void>(
      :final Failure failure,
    ) when !controller.isClosed) {
      controller.addError(failure);
    }
  }

  Future<Profile> _requireProfile(int profileId) async {
    final Profile? profile = await (_db.select(
      _db.profiles,
    )..where(($ProfilesTable p) => p.id.equals(profileId))).getSingleOrNull();
    if (profile == null) {
      throw const NotFoundFailure('پروفایل مورد نظر یافت نشد.');
    }
    return profile;
  }

  Future<void> _ensureUniqueName(String name, {int? excludingId}) async {
    final List<Profile> profiles = await _db.select(_db.profiles).get();
    final String normalized = name.toLowerCase();
    final bool duplicate = profiles.any(
      (Profile profile) =>
          profile.id != excludingId &&
          profile.name.trim().toLowerCase() == normalized,
    );
    if (duplicate) {
      throw const DatabaseFailure('پروفایلی با این نام قبلاً ثبت شده است.');
    }
  }

  Future<int> _countActiveProfiles() async {
    final Expression<int> count = _db.profiles.id.count();
    final TypedResult row =
        await (_db.selectOnly(_db.profiles)
              ..addColumns([count])
              ..where(_db.profiles.isActive.equals(true)))
            .getSingle();
    return row.read(count) ?? 0;
  }

  Future<int?> _readActiveProfileId() async {
    final AppSetting? setting =
        await (_db.select(_db.appSettings)..where(
              ($AppSettingsTable s) =>
                  s.key.equals(SettingKeys.activeProfileId),
            ))
            .getSingleOrNull();
    return int.tryParse(setting?.value ?? '');
  }

  Future<void> _writeActiveProfileId(int profileId) async {
    await _db
        .into(_db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(
            key: SettingKeys.activeProfileId,
            value: profileId.toString(),
            updatedAt: Value(DateTime.now()),
          ),
        );
  }

  String _cleanName(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ');

  Failure? _validateName(String name) {
    if (name.isEmpty) {
      return const ValidationFailure(<String, String>{
        'name': 'نام پروفایل نمی‌تواند خالی باشد.',
      }, message: 'نام پروفایل نمی‌تواند خالی باشد.');
    }
    if (name.length > AppConstants.maxProfileNameLength) {
      return const ValidationFailure(<String, String>{
        'name': 'نام پروفایل بیش از حد طولانی است.',
      }, message: 'نام پروفایل بیش از حد طولانی است.');
    }
    return null;
  }

  ProfileEntity _mapProfile(Profile row) => ProfileEntity(
    id: row.id,
    name: row.name,
    isActive: row.isActive,
    createdAt: row.createdAt,
  );

  Failure _mapError(Object error, StackTrace stackTrace) =>
      error is Failure ? error : mapDatabaseError(error, stackTrace);
}
