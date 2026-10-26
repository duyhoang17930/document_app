import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:document_app/src/services/cloud_documents.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/src/services/document_template_library.dart';

void main() {
  CloudReply reply(Object data) =>
      CloudReply(200, Uint8List.fromList(utf8.encode(jsonEncode(data))));
  test(
    'Dropbox Unicode paths use ASCII headers and preserve content',
    () async {
      final paths = <String>[];
      final bytes = Uint8List.fromList([0, 255, 1]);
      final cloud = CloudDocuments(
        CloudProvider.dropbox,
        accessTokenProvider: () async => 'test',
        transport: (method, uri, headers, body) async {
          final arg = headers['Dropbox-API-Arg']!;
          expect(arg.codeUnits.every((c) => c < 128), isTrue);
          paths.add((jsonDecode(arg) as Map)['path'] as String);
          if (uri.path.endsWith('upload')) {
            expect(body, bytes);
            return reply({});
          }
          return CloudReply(200, bytes);
        },
      );
      const name = 'B\u1ea3ng \u0111i\u1ec3m \ud83d\udcc4.xlsx';
      await cloud.upload(name, bytes, folder: '/school');
      final file = await cloud.download(const CloudFile('/school/$name', name));
      expect(paths, ['/school/$name', '/school/$name']);
      expect(file.$2, bytes);
    },
  );
  test('Drive lists next page and exports native Sheets to XLSX', () async {
    final requests = <Uri>[];
    final cloud = CloudDocuments(
      CloudProvider.googleDrive,
      accessTokenProvider: () async => 'test',
      transport: (method, uri, headers, body) async {
        expect(headers['Authorization'], 'Bearer test');
        requests.add(uri);
        if (uri.path.endsWith('/export')) {
          return CloudReply(200, Uint8List.fromList([1, 2]));
        }
        return reply({
          'files': [
            {
              'id': 'sheet1',
              'name': 'Budget',
              'mimeType': 'application/vnd.google-apps.spreadsheet',
            },
          ],
          'nextPageToken': 'page2',
        });
      },
    );
    final page = await cloud.list(folder: 'parent');
    await cloud.list(folder: 'parent', cursor: page.cursor);
    final downloaded = await cloud.download(page.files.single);
    expect(requests[1].queryParameters['pageToken'], 'page2');
    expect(requests.last.path, '/drive/v3/files/sheet1/export');
    expect(
      requests.last.queryParameters['mimeType'],
      contains('spreadsheetml.sheet'),
    );
    expect(downloaded.$1, 'Budget.xlsx');
  });
  test(
    'Cloud authorization failures invalidate token and never return error body as file',
    () async {
      var connections = 0;
      final cloud = CloudDocuments(
        CloudProvider.dropbox,
        accessTokenProvider: () async {
          connections++;
          return 'test';
        },
        transport: (_, uri, headers, body) async =>
            CloudReply(401, Uint8List(0)),
      );
      await expectLater(
        cloud.download(const CloudFile('/file', 'file')),
        throwsStateError,
      );
      await expectLater(
        cloud.download(const CloudFile('/file', 'file')),
        throwsStateError,
      );
      expect(connections, 2);
    },
  );
  test(
    'Chart sparse indices remain gaps; unsupported grouping and combo rejected',
    () {
      final pkg = OoxmlPackage.open(LocalDocumentFactory.pptx());
      final model = PresentationDocument(pkg);
      void chart(String contents) {
        final bytes = Uint8List.fromList(
          utf8.encode(
            '<chartSpace><chart><plotArea>$contents</plotArea></chart></chartSpace>',
          ),
        );
        if (pkg.partNames.contains('ppt/charts/chart1.xml')) {
          pkg.replacePart('ppt/charts/chart1.xml', bytes);
        } else {
          pkg.addPart('ppt/charts/chart1.xml', bytes);
        }
      }

      const series =
          '<ser><cat><strLit><ptCount val="3"/><pt idx="0"><v>A</v></pt><pt idx="2"><v>C</v></pt></strLit></cat><val><numLit><ptCount val="3"/><pt idx="0"><v>2</v></pt><pt idx="2"><v>8</v></pt></numLit></val></ser>';
      chart('<lineChart>$series</lineChart>');
      final data = model.readChart('ppt/charts/chart1.xml')!;
      expect(data.categories, ['A', '', 'C']);
      expect(data.series.single[1].isNaN, isTrue);
      expect(data.series.single[2], 8);
      chart('<barChart><grouping val="stacked"/>$series</barChart>');
      expect(model.readChart('ppt/charts/chart1.xml'), isNull);
      chart('<barChart><grouping val="percentStacked"/>$series</barChart>');
      expect(model.readChart('ppt/charts/chart1.xml'), isNull);
      chart('<barChart><barDir val="bar"/>$series</barChart>');
      expect(model.readChart('ppt/charts/chart1.xml'), isNull);
      chart('<barChart>$series</barChart><lineChart>$series</lineChart>');
      expect(model.readChart('ppt/charts/chart1.xml'), isNull);
      chart('<barChart><barDir val="bar"/>$series</barChart>');
      expect(model.readChart('ppt/charts/chart1.xml'), isNull);
      chart('<areaChart>$series</areaChart><lineChart>$series</lineChart>');
      expect(model.readChart('ppt/charts/chart1.xml'), isNull);
      chart('<areaChart>$series</areaChart>');
      expect(model.readChart('ppt/charts/chart1.xml'), isNull);
      chart('<lineChart><grouping val="stacked"/>$series</lineChart>');
      expect(model.readChart('ppt/charts/chart1.xml'), isNull);
      chart('<doughnutChart>$series$series</doughnutChart>');
      expect(model.readChart('ppt/charts/chart1.xml'), isNull);
    },
  );
}
