import 'dart:convert';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vira_study/cloud.dart';
import 'package:vira_study/library.dart';
import 'package:vira_study/snapshot.dart';
import 'package:vira_study/youtube.dart';
import 'sync_test.dart' show unexpected;

void main() {
  late Library db;
  const id = '123-test.apps.googleusercontent.com';
  late String account;
  late int asks, renewals;
  late bool offline;
  CloudSession open() => CloudSession(
    db,
    authorize: (client, saved) async {
      expect(client, id);
      if (saved == null) {
        asks++;
      } else {
        expect(saved, 'sealed-test');
        renewals++;
      }
      if (offline) throw const Problem('offline');
      return ('temporary-$renewals', 'sealed-test');
    },
    client: () => MockClient((req) async {
      if (req.url.path.endsWith('/about')) {
        return http.Response(
          jsonEncode({
            'user': {
              'permissionId': account,
              'emailAddress': 'fixture@example.test',
            },
          }),
          200,
        );
      }
      if (req.headers['Authorization'] == 'Bearer temporary-0') {
        return http.Response('', 401);
      }
      return http.Response('', 429);
    }),
  );
  setUp(() {
    db = Library(NativeDatabase.memory());
    account = 'person1';
    asks = 0;
    renewals = 0;
    offline = false;
  });
  tearDown(() => db.close());
  test(
    'Reopening restores the account without interactive sign-in and logout forgets it',
    () async {
      final a = open();
      await a.connect(id);
      expect(
        await db.preference(CloudSession.key),
        isNot(contains('temporary-')),
      );
      expect(backup(await db.snapshot()), isNot(contains('sealed-test')));
      final b = open();
      expect(await b.resume(), isTrue);
      expect(b.drive?.owner, account);
      expect(asks, 1);
      await b.disconnect();
      expect(await open().resume(), isFalse);
      await expectLater(a.sync(unexpected), throwsA(isA<Problem>()));
      expect(a.drive, isNull);
    },
  );
  test(
    'Offline failure retains grant and wrong account cannot be restored',
    () async {
      await open().connect(id);
      offline = true;
      final b = open();
      await expectLater(b.resume(), throwsA(isA<Problem>()));
      offline = false;
      account = 'other';
      await expectLater(b.resume(), throwsA(isA<Problem>()));
      expect(b.drive, isNull);
      account = 'person1';
      expect(await b.resume(), isTrue);
      expect(asks, 1);
    },
  );
  test(
    'Expired Drive request renews once and reports independent errors',
    () async {
      final a = open();
      await a.connect(id);
      await expectLater(
        a.sync(unexpected),
        throwsA(
          isA<Problem>().having((e) => e.message, 'error', contains('busy')),
        ),
      );
      expect(asks, 1);
      expect(renewals, 1);
    },
  );
}
