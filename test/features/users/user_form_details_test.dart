import 'package:drift/native.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/core/database/app_database.dart';
import 'package:nfc_attendance/core/errors/failure.dart';
import 'package:nfc_attendance/core/errors/result.dart';
import 'package:nfc_attendance/features/users/data/drift_users_repository.dart';
import 'package:nfc_attendance/features/users/domain/user_entity.dart';
import 'package:nfc_attendance/features/users/domain/users_use_cases.dart';

/// Synthetic national code with a valid check digit.
const String kCode = '0012345679';

void main() {
  late AppDatabase db;
  late DateTime now;
  late DriftUsersRepository repo;
  late SaveUserUseCase save;
  late int profileId;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    now = DateTime(2026, 10, 25, 10); // 1405/08/03
    repo = DriftUsersRepository(db, clock: () => now);
    save = SaveUserUseCase(repo, clock: () => now);
    profileId = (await db.select(db.profiles).getSingle()).id;
  });
  tearDown(() => db.close());

  Future<int> create({
    String? code,
    String? year,
    String? size,
    bool selected = false,
  }) async => (await save(
    profileId: profileId,
    fullName: 'ورزشکار نمونه',
    ageGroup: 'زیر ۱۲ سال',
    sport: 'فوتبال',
    nationalCode: code,
    birthYear: year,
    size: size,
    isSelected: selected,
  )).valueOrNull!;

  test(
    'registration stores every form field, Persian digits accepted',
    () async {
      final int id = await create(
        code: '۰۰۱۲۳۴۵۶۷۹',
        year: '۱۳۹۲',
        size: ' M ',
        selected: true,
      );
      final UserFormDetails d = (await repo.getUserById(
        id,
      )).valueOrNull!.user.details;
      expect(d.nationalCode, kCode);
      expect(d.birthYear, 1392);
      expect(d.size, 'M');
      expect(d.isSelected, isTrue);
      expect(d.entryYear, 1405);
    },
  );

  test('optional fields may stay empty', () async {
    final int id = await create(code: '', year: ' ', size: '');
    final UserFormDetails d = (await repo.getUserById(
      id,
    )).valueOrNull!.user.details;
    expect(d.nationalCode, isNull);
    expect(d.birthYear, isNull);
    expect(d.size, isNull);
    expect(d.isSelected, isFalse);
  });

  test(
    'invalid national code, year and size are rejected in Persian',
    () async {
      final Result<int> r = await save(
        profileId: profileId,
        fullName: 'ورزشکار نمونه',
        ageGroup: 'زیر ۱۲ سال',
        sport: 'فوتبال',
        nationalCode: '0012345678',
        birthYear: '1410',
        size: 'x' * 21,
      );
      final ValidationFailure f = r.failureOrNull! as ValidationFailure;
      expect(f.fieldErrors['nationalCode'], 'کد ملی معتبر نیست.');
      expect(f.fieldErrors.keys, containsAll(<String>['birthYear', 'size']));
      expect(await db.select(db.users).get(), isEmpty);
    },
  );

  test('update changes fields and keeps entry year', () async {
    final int id = await create(code: kCode, year: '1392');
    final Result<int> r = await save(
      id: id,
      profileId: profileId,
      fullName: 'ورزشکار نمونه',
      ageGroup: 'زیر ۱۲ سال',
      sport: 'فوتبال',
      nationalCode: '',
      birthYear: '1393',
      size: 'L',
    );
    expect(r.isSuccess, isTrue);
    final UserFormDetails d = (await repo.getUserById(
      id,
    )).valueOrNull!.user.details;
    expect(d.nationalCode, isNull);
    expect(d.birthYear, 1393);
    expect(d.size, 'L');
    expect(d.entryYear, 1405);
  });

  test('membership: opens on create, closes on deactivate, reopens', () async {
    final int id = await create();
    Future<List<MembershipPeriod>> load() =>
        (db.select(db.membershipPeriods)
              ..where((m) => m.userId.equals(id))
              ..orderBy([(m) => OrderingTerm.asc(m.id)]))
            .get();

    expect((await load()).single.startDay, '2026-10-25');
    expect((await load()).single.endDay, null);

    now = DateTime(2026, 11, 5, 9);
    await repo.setUserActive(id: id, isActive: false);
    expect((await load()).single.endDay, '2026-11-05');

    // Deactivating twice changes nothing.
    await repo.setUserActive(id: id, isActive: false);
    expect(await load(), hasLength(1));

    now = DateTime(2026, 11, 20, 9);
    await repo.setUserActive(id: id, isActive: true);
    final List<MembershipPeriod> all = await load();
    expect(all, hasLength(2));
    expect(all.last.startDay, '2026-11-20');
    expect(all.last.endDay, null);
  });

  test('audit log records changes but never the national code', () async {
    final int id = await create(code: kCode, year: '1392');
    await save(
      id: id,
      profileId: profileId,
      fullName: 'ورزشکار ویرایش‌شده',
      ageGroup: 'زیر ۱۲ سال',
      sport: 'فوتبال',
      nationalCode: kCode,
    );
    await repo.setUserActive(id: id, isActive: false);

    final List<AuditLogData> log = await (db.select(
      db.auditLog,
    )..orderBy([(a) => OrderingTerm.asc(a.id)])).get();
    expect(log.map((AuditLogData a) => a.action), <String>[
      'user.create',
      'user.update',
      'user.deactivate',
    ]);
    for (final AuditLogData a in log) {
      expect('${a.before}${a.after}', isNot(contains(kCode)));
      expect(a.entityId, '$id');
    }
    expect(log[1].after, contains('"hasNationalCode":true'));
    expect(log[1].after, contains('ورزشکار ویرایش‌شده'));
  });
}
