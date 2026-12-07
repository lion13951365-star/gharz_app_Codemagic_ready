import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class PdfReportService {
  Future<void> printGroupReport({
    required int fundId,
    required String groupName,
    required String periodLabel,
    required String currency,
    required List<Map<String, Object?>> members,
    required List<Map<String,String>> columns,
    required Map<String, String> totals,
    double fontScale = 1.0,
  }) async {
    final scale = (fontScale.clamp(1.0, 1.7) * 1.15).toDouble();
    final fontData = await rootBundle.load('assets/fonts/NotoNaskhArabicUI.ttf');
    final font = pw.Font.ttf(fontData);
    final navy = pdf.PdfColor.fromHex('#192F50');
    final teal = pdf.PdfColor.fromHex('#138A91');
    final pale = pdf.PdfColor.fromHex('#EAF2F6');
    final pageBg = pdf.PdfColor.fromHex('#F5F7FB');
    final border = pdf.PdfColor.fromHex('#D8E2EC');

    pw.Widget headerCell(String value) => pw.Container(
      color: pale,
      padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 9),
      alignment: pw.Alignment.center,
      child: pw.Text(value, textDirection: pw.TextDirection.rtl,
        textAlign: pw.TextAlign.center,
        style: pw.TextStyle(font: font, fontSize: 18 * scale,
          fontWeight: pw.FontWeight.bold, color: navy)),
    );
    pw.Widget dataCell(String value, {bool bold = false, double size = 17}) => pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 9),
      alignment: pw.Alignment.center,
      child: pw.Text(value, textDirection: pw.TextDirection.rtl,
        textAlign: pw.TextAlign.center,
        style: pw.TextStyle(font: font, fontSize: (size + 2) * scale,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal, color: navy)),
    );
    pw.Widget summaryCard(String label, String value) => pw.Expanded(
      child: pw.Container(
        margin: const pw.EdgeInsets.symmetric(horizontal: 3),
        padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 9),
        decoration: pw.BoxDecoration(color: pdf.PdfColors.white,
          border: pw.Border.all(color: border),
          borderRadius: pw.BorderRadius.circular(7)),
        child: pw.Column(children: [
          pw.Text(label, textDirection: pw.TextDirection.rtl,
            style: pw.TextStyle(font: font, fontSize: 19 * scale,
              color: pdf.PdfColor.fromHex('#64748B'))),
          pw.SizedBox(height: 5),
          pw.Text(value, textDirection: pw.TextDirection.rtl,
            style: pw.TextStyle(font: font, fontSize: 20 * scale,
              fontWeight: pw.FontWeight.bold, color: teal)),
        ]),
      ),
    );

    final rowFontSize = columns.length > 7 ? 16.0 : 17.0;
    final tableRows = <pw.TableRow>[
      pw.TableRow(children: [
        headerCell('ردیف'),
        ...columns.map((column) => headerCell(column['label'] ?? '')),
      ]),
      ...members.asMap().entries.map((entry) {
        final row = entry.value;
        final values = columns.map((column) => (row[column['key']] ?? '—').toString()).toList();
        final fill = entry.key.isEven ? pdf.PdfColors.white : pageBg;
        return pw.TableRow(
          decoration: pw.BoxDecoration(color: fill),
          children: [
            dataCell('${entry.key + 1}', size: rowFontSize),
            ...List.generate(values.length, (i) => dataCell(values[i],
              bold: columns[i]['key'] == 'memberName', size: columns[i]['key'] == 'memberName' ? rowFontSize : rowFontSize + 2)),
          ],
        );
      }),
      pw.TableRow(
        decoration: pw.BoxDecoration(color: pdf.PdfColor.fromHex('#E8F4F3')),
        children: [
          dataCell(''),
          dataCell('جمع کل گروه', bold: true, size: rowFontSize),
          ...columns.skip(1).map((column) => dataCell(
            totals['${column['key']}Text'] ?? '', bold: true, size: rowFontSize)),
        ],
      ),
    ];

    final summaryColumns = columns.skip(1).where((column) =>
      {'share','saving','grant','loanOutstanding','loanTotal'}.contains(column['key'])).toList();
    final doc = pw.Document(title: 'گزارش مالی اعضای صندوق');
    doc.addPage(pw.MultiPage(
      pageFormat: pdf.PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(14),
      build: (context) => [
        // هر بخش جداگانه به MultiPage داده می‌شود تا سربرگ باعث انتقال کل جدول
        // به صفحه دوم و خالی ماندن صفحه اول نشود.
        pw.Container(
          color: navy,
          padding: const pw.EdgeInsets.all(10),
          child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 13, vertical: 9),
              decoration: pw.BoxDecoration(color: pdf.PdfColor.fromHex('#27496D'),
                borderRadius: pw.BorderRadius.circular(8)),
              child: pw.Text('گزارش تا تاریخ انتخاب‌شده', textDirection: pw.TextDirection.rtl,
                style: pw.TextStyle(font: font, fontSize: 15 * scale, color: pdf.PdfColors.white)),
            ),
            pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
              pw.Text('گزارش مالی اعضای صندوق', textDirection: pw.TextDirection.rtl,
                style: pw.TextStyle(font: font, fontSize: 30 * scale,
                  fontWeight: pw.FontWeight.bold, color: pdf.PdfColors.white)),
              pw.SizedBox(height: 3),
              pw.Text(groupName, textDirection: pw.TextDirection.rtl,
                style: pw.TextStyle(font: font, fontSize: 21 * scale,
                  color: pdf.PdfColor.fromHex('#D8E6F3'))),
              pw.Text(periodLabel, textDirection: pw.TextDirection.rtl,
                style: pw.TextStyle(font: font, fontSize: 17 * scale,
                  color: pdf.PdfColor.fromHex('#D8E6F3'))),
            ]),
          ]),
        ),
        pw.SizedBox(height: 10),
        pw.Row(children: [
          summaryCard('تعداد اعضا', '${members.length} نفر'),
          ...summaryColumns.map((column) => summaryCard(
            column['label'] ?? '', totals['${column['key']}Text'] ?? '—')),
        ]),
        pw.SizedBox(height: 10),
        pw.Table(
          border: pw.TableBorder.all(color: border, width: .65),
          columnWidths: {
            0: const pw.FixedColumnWidth(32),
            for (var i = 0; i < columns.length; i++)
              i + 1: pw.FlexColumnWidth(columns[i]['key'] == 'memberName' ? 2.2 : 1.15),
          },
          children: tableRows,
        ),
        pw.SizedBox(height: 9),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: pw.BoxDecoration(color: pdf.PdfColor.fromHex('#E8F4F3'),
            border: pw.Border.all(color: pdf.PdfColor.fromHex('#C8E5E3')),
            borderRadius: pw.BorderRadius.circular(8)),
          child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.Text('صندوق‌یار  |  گزارش قابل اشتراک با اعضا',
              textDirection: pw.TextDirection.rtl,
              style: pw.TextStyle(font: font, fontSize: 15 * scale, color: teal)),
            pw.Text('مبالغ از ابتدای عضویت تا تاریخ گزارش محاسبه شده‌اند.',
              textDirection: pw.TextDirection.rtl,
              style: pw.TextStyle(font: font, fontSize: 16 * scale,
                color: pdf.PdfColor.fromHex('#64748B'))),
          ]),
        ),
      ],
    ));
    await Printing.layoutPdf(onLayout: (format) => doc.save());
  }
}
