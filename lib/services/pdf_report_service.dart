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
    required Map<String, String> totals,
  }) async {
    final fontData = await rootBundle.load('assets/fonts/NotoNaskhArabicUI.ttf');
    final font = pw.Font.ttf(fontData);
    final navy = pdf.PdfColor.fromHex('#192F50');
    final teal = pdf.PdfColor.fromHex('#138A91');
    final pale = pdf.PdfColor.fromHex('#EAF2F6');
    final pageBg = pdf.PdfColor.fromHex('#F5F7FB');
    final border = pdf.PdfColor.fromHex('#D8E2EC');
    final textStyle = pw.TextStyle(font: font, fontSize: 8.5, color: navy);
    pw.Widget headerCell(String value) => pw.Container(
      color: pale, padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      alignment: pw.Alignment.center,
      child: pw.Text(value, textAlign: pw.TextAlign.center,
        style: pw.TextStyle(font: font, fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: navy)),
    );
    pw.Widget dataCell(String value, {bool bold = false, double size = 8.2}) => pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 7), alignment: pw.Alignment.center,
      child: pw.Text(value, textAlign: pw.TextAlign.center,
        style: pw.TextStyle(font: font, fontSize: size, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal, color: navy)),
    );
    pw.Widget summaryCard(String label, String value) => pw.Expanded(
      child: pw.Container(
        margin: const pw.EdgeInsets.symmetric(horizontal: 3), padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 9),
        decoration: pw.BoxDecoration(color: pdf.PdfColors.white, border: pw.Border.all(color: border), borderRadius: pw.BorderRadius.circular(7)),
        child: pw.Column(children: [
          pw.Text(label, style: pw.TextStyle(font: font, fontSize: 8, color: pdf.PdfColor.fromHex('#64748B'))),
          pw.SizedBox(height: 5),
          pw.Text(value, style: pw.TextStyle(font: font, fontSize: 10, fontWeight: pw.FontWeight.bold, color: teal)),
        ]),
      ),
    );
    final tableRows = <pw.TableRow>[
      pw.TableRow(children: [
        headerCell('ردیف'), headerCell('نام عضو'), headerCell('سهم واریزی'),
        headerCell('پس‌انداز'), headerCell('بلاعوض'), headerCell('تاریخ دریافت وام'),
        headerCell('مبلغ وام'), headerCell('قسط ماهانه'), headerCell('جمع وام دریافتی'),
      ]),
      ...members.asMap().entries.map((entry) {
        final row = entry.value;
        final cells = [
          '\${entry.key + 1}', (row['memberName'] ?? '—').toString(),
          (row['share'] ?? '—').toString(), (row['saving'] ?? '—').toString(),
          (row['grant'] ?? '—').toString(), (row['loanDate'] ?? '—').toString(),
          (row['loanAmount'] ?? '—').toString(), (row['installment'] ?? '—').toString(),
          (row['loanTotal'] ?? '—').toString(),
        ];
        final fill = entry.key.isEven ? pdf.PdfColors.white : pageBg;
        return pw.TableRow(decoration: pw.BoxDecoration(color: fill), children: cells.map((value) => dataCell(value)).toList());
      }),
      pw.TableRow(
        decoration: pw.BoxDecoration(color: pdf.PdfColor.fromHex('#E8F4F3')),
        children: [
          dataCell(''), dataCell('جمع کل گروه', bold: true),
          dataCell(totals['shareText'] ?? '—', bold: true),
          dataCell(totals['savingText'] ?? '—', bold: true),
          dataCell(totals['grantText'] ?? '—', bold: true),
          dataCell(''), dataCell(''), dataCell(''),
          dataCell(totals['loanTotalText'] ?? '—', bold: true),
        ],
      ),
    ];
    final doc = pw.Document(title: 'گزارش مالی اعضای صندوق');
    doc.addPage(pw.MultiPage(
      pageFormat: pdf.PdfPageFormat.a4.landscape, margin: const pw.EdgeInsets.all(22),
      build: (context) => [
        pw.Directionality(
          textDirection: pw.TextDirection.rtl,
          child: pw.Container(
            color: pageBg, padding: const pw.EdgeInsets.all(10),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                decoration: pw.BoxDecoration(color: navy, borderRadius: pw.BorderRadius.circular(12)),
                child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                    decoration: pw.BoxDecoration(color: pdf.PdfColor.fromHex('#27496D'), borderRadius: pw.BorderRadius.circular(8)),
                    child: pw.Text('گزارش دوره‌ای', style: pw.TextStyle(font: font, fontSize: 11, color: pdf.PdfColors.white)),
                  ),
                  pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
                    pw.Text('گزارش مالی اعضای صندوق', style: pw.TextStyle(font: font, fontSize: 18, fontWeight: pw.FontWeight.bold, color: pdf.PdfColors.white)),
                    pw.SizedBox(height: 3),
                    pw.Text(groupName, style: pw.TextStyle(font: font, fontSize: 11, color: pdf.PdfColor.fromHex('#D8E6F3'))),
                    pw.Text('دوره گزارش: $periodLabel', style: pw.TextStyle(font: font, fontSize: 9, color: pdf.PdfColor.fromHex('#D8E6F3'))),
                  ]),
                ]),
              ),
              pw.SizedBox(height: 10),
              pw.Row(children: [
                summaryCard('تعداد اعضا', '\${members.length} نفر'),
                summaryCard('مجموع سهم واریزی', totals['shareText'] ?? '—'),
                summaryCard('مجموع پس‌انداز', totals['savingText'] ?? '—'),
                summaryCard('مجموع وام دریافتی', totals['loanTotalText'] ?? '—'),
              ]),
              pw.SizedBox(height: 10),
              pw.Table(
                border: pw.TableBorder.all(color: border, width: .55),
                columnWidths: const {
                  0: pw.FixedColumnWidth(28), 1: pw.FlexColumnWidth(2.4),
                  2: pw.FlexColumnWidth(1.25), 3: pw.FlexColumnWidth(1.15),
                  4: pw.FlexColumnWidth(1.1), 5: pw.FlexColumnWidth(1.35),
                  6: pw.FlexColumnWidth(1.1), 7: pw.FlexColumnWidth(1.1),
                  8: pw.FlexColumnWidth(1.3),
                },
                children: tableRows,
              ),
              pw.SizedBox(height: 9),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: pw.BoxDecoration(color: pdf.PdfColor.fromHex('#E8F4F3'), border: pw.Border.all(color: pdf.PdfColor.fromHex('#C8E5E3')), borderRadius: pw.BorderRadius.circular(8)),
                child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                  pw.Text('صندوق‌یار  |  گزارش قابل اشتراک با اعضا', style: pw.TextStyle(font: font, fontSize: 9, color: teal)),
                  pw.Text('جمع کل گروه پس از محاسبه از اطلاعات برنامه درج شده است.', style: textStyle),
                ]),
              ),
            ]),
          ),
        ),
      ],
    ));
    await Printing.layoutPdf(onLayout: (format) => doc.save());
  }
}
