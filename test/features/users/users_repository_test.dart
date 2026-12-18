import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/core/database/app_database.dart';
import 'package:nfc_attendance/core/errors/failure.dart';
import 'package:nfc_attendance/core/errors/result.dart';
import 'package:nfc_attendance/features/users/data/drift_users_repository.dart';
import 'package:nfc_attendance/features/users/domain/user_entity.dart';
import 'package:nfc_attendance/features/users/domain/users_use_cases.dart';

void main() {
  late AppDatabase db;
  late DriftUsersRepository repository;
  late SaveUserUseCase saveUser;
  late AssignNfcCardUseCase assignCard;
  late int profileId;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repository = DriftUsersRepository(db);
    saveUser = SaveUserUseCase(repository);
    assignCard = AssignNfcCardUseCase(repository);
    profileId = (await db.select(db.profiles).getSingle()).id;
  });

  tearDown(() async {
    await db.close();
  });

  group('UsersRepository & UseCases', () {
    test(
      'SaveUserUseCase validates required fields and age group length',
      () async {
        final Result<int> invalid = await saveUser(
          profileId: profileId,
          fullName: '   ',
          ageGroup: '',
          sport: '',
        );

        expect(invalid.isFailure, isTrue);
        final Failure failure = invalid.failureOrNull!;
        expect(failure, isA<ValidationFailure>());
        final ValidationFailure vf = failure as ValidationFailure;
        expect(vf.fieldErrors.containsKey('fullName'), isTrue);
        expect(vf.fieldErrors.containsKey('ageGroup'), isTrue);
        expect(vf.fieldErrors.containsKey('sport'), isTrue);
      },
    );

    test('creates, updates, and soft-deletes a user', () async {
      final Result<int> createResult = await saveUser(
        profileId: profileId,
        fullName: 'علی رضایی',
        ageGroup: '۱۲ سال',
        sport: 'فوتسال',
      );
      expect(createResult.isSuccess, isTrue);
      final int userId = createResult.valueOrNull!;

      final Result<int> updateResult = await saveUser(
        id: userId,
        profileId: profileId,
        fullName: 'علی رضایی‌فر',
        ageGroup: 'کادر',
        sport: 'والیبال',
      );
      expect(updateResult.isSuccess, isTrue);

      final Result<UserWithCards> fetched = await repository.getUserById(
        userId,
      );
      expect(fetched.valueOrNull!.user.fullName, 'علی رضایی‌فر');
      expect(fetched.valueOrNull!.user.sport, 'والیبال');

      await repository.setUserActive(id: userId, isActive: false);
      final List<UserWithCards> activeOnly = await repository
          .watchUsers(profileId: profileId)
          .first;
      expect(activeOnly, isEmpty);
    });

    test('filters users and cards by the requested profile', () async {
      final int secondProfileId = await db
          .into(db.profiles)
          .insert(ProfilesCompanion.insert(name: 'پروفایل دوم'));
      final int firstUserId = (await saveUser(
        profileId: profileId,
        fullName: 'کاربر پروفایل اول',
        ageGroup: 'جوان',
        sport: 'فوتبال',
      )).valueOrNull!;
      final int secondUserId = (await saveUser(
        profileId: secondProfileId,
        fullName: 'کاربر پروفایل دوم',
        ageGroup: 'جوان',
        sport: 'والیبال',
      )).valueOrNull!;
      await assignCard(userId: firstUserId, rawUid: 'AA:11:11:11');
      await assignCard(userId: secondUserId, rawUid: 'AA:22:22:22');

      final List<UserWithCards> firstProfileUsers = await repository
          .watchUsers(profileId: profileId)
          .first;
      final List<UserWithCards> secondProfileUsers = await repository
          .watchUsers(profileId: secondProfileId)
          .first;

      expect(firstProfileUsers.single.user.id, firstUserId);
      expect(firstProfileUsers.single.cards.single.uid, 'AA111111');
      expect(secondProfileUsers.single.user.id, secondUserId);
      expect(secondProfileUsers.single.cards.single.uid, 'AA222222');
    });

    test(
      'prevents assigning the same card UID to two different users',
      () async {
        final int user1 = (await saveUser(
          profileId: profileId,
          fullName: 'کاربر اول',
          ageGroup: 'جوان',
          sport: 'کشتی',
        )).valueOrNull!;
        final int user2 = (await saveUser(
          profileId: profileId,
          fullName: 'کاربر دوم',
          ageGroup: 'جوان',
          sport: 'کشتی',
        )).valueOrNull!;

        final Result<NfcCardEntity> firstBind = await assignCard(
          userId: user1,
          rawUid: 'd4:27:88:ce',
        );
        expect(firstBind.isSuccess, isTrue);

        final Result<NfcCardEntity> duplicateBind = await assignCard(
          userId: user2,
          rawUid: 'D4-27-88-CE',
        );
        expect(duplicateBind.isFailure, isTrue);
        expect(duplicateBind.failureOrNull, isA<DatabaseFailure>());
      },
    );

    test(
      'deactivates card and allows reactivating for the same user',
      () async {
        final int userId = (await saveUser(
          profileId: profileId,
          fullName: 'رضا محمدی',
          ageGroup: 'نوجوان',
          sport: 'شنا',
        )).valueOrNull!;

        final NfcCardEntity card = (await assignCard(
          userId: userId,
          rawUid: 'AA:BB:CC:DD',
        )).valueOrNull!;
        expect(card.isActive, isTrue);

        final Result<void> deactivated = await repository.deactivateCard(
          card.id,
        );
        expect(deactivated.isSuccess, isTrue);

        final UserWithCards afterDeactivate = (await repository.getUserById(
          userId,
        )).valueOrNull!;
        expect(afterDeactivate.activeCardCount, 0);

        final Result<NfcCardEntity> reactivated = await assignCard(
          userId: userId,
          rawUid: 'aabbccdd',
        );
        expect(reactivated.isSuccess, isTrue);
        expect(reactivated.valueOrNull!.isActive, isTrue);
      },
    );
  });
}
