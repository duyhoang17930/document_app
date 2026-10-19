import 'dart:io';
import 'package:document_app/src/services/word_review_identity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'offline author survives fresh instances and failed input keeps it',
    () async {
      final root = await Directory.systemTemp.createTemp('review-identity-');
      addTearDown(() => root.delete(recursive: true));
      final identity = WordReviewIdentity(root: root);
      expect(await identity.load(), 'User');
      await identity.save('Nguyễn B 😀');
      expect(await WordReviewIdentity(root: root).load(), 'Nguyễn B 😀');
      await identity.save('Người đánh giá C');
      expect(await WordReviewIdentity(root: root).load(), 'Người đánh giá C');
      await expectLater(identity.save('  '), throwsArgumentError);
      expect(await identity.load(), 'Người đánh giá C');
    },
  );
}
