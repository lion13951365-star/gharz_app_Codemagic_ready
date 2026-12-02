import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../data/app_database.dart';
import '../utils/formatters.dart';

class PdfReportService {
  Future<void> printTransactions(int fundId,{DateTime? from,DateTime? to,int? memberId,int? groupId,String? type,String periodLabel='همه دوره‌ها'}) async {
    final db=await AppDatabase.instance.database;
    final fund=(await db.query('funds',where:'id=?',whereArgs:[fundId])).first;
    final currency=fund['currency'] as String;
    final allRows=await AppDatabase.instance.transactions(fundId);
    final groupMembers=groupId==null?null:(await db.query('members',columns:['id'],where:'fund_id=? AND group_id=?',whereArgs:[fundId,groupId])).map((m)=>m['id']).toSet();
    final rows=allRows.where((r){
      final d=DateTime.parse(r['date'] as String);
      return (from==null||!d.isBefore(from)) && (to==null||d.isBefore(to.add(const Duration(days:1)))) && (memberId==null||r['member_id']==memberId) && (groupMembers==null||(r['member_id']!=null&&groupMembers.contains(r['member_id']))) && (type==null||r['type']==type);
    }).toList();
    final fontData=await rootBundle.load('assets/fonts/NotoNaskhArabicUI.ttf');
    final font=pw.Font.ttf(fontData);
    final style=(double size)=>pw.TextStyle(font:font,fontSize:size);
    final doc=pw.Document(title:'گزارش گردش مالی صندوق');
    doc.addPage(pw.MultiPage(
      pageFormat:pdf.PdfPageFormat.a4,
      build:(context)=>[
        pw.Directionality(
          textDirection:pw.TextDirection.rtl,
          child:pw.Column(
            crossAxisAlignment:pw.CrossAxisAlignment.stretch,
            children:[
              pw.Container(padding:const pw.EdgeInsets.all(14),decoration:pw.BoxDecoration(color:pdf.PdfColor.fromHex('#17324D'),borderRadius:pw.BorderRadius.circular(8)),child:pw.Column(crossAxisAlignment:pw.CrossAxisAlignment.start,children:[
                pw.Text('گزارش مالی صندوق',style:pw.TextStyle(font:font,fontSize:20,color:pdf.PdfColors.white)),
                pw.Text(fund['name'] as String,style:pw.TextStyle(font:font,fontSize:15,color:pdf.PdfColors.white)),
                pw.Text('دوره گزارش: $periodLabel',style:pw.TextStyle(font:font,fontSize:11,color:pdf.PdfColors.white)),
              ])),
              pw.Text('تاریخ تهیه: ${jalali(DateTime.now())}',style:style(10)),
              pw.SizedBox(height:12),
              ...rows.map((r)=>pw.Container(
                margin:const pw.EdgeInsets.only(bottom:6),
                padding:const pw.EdgeInsets.all(8),
                decoration:pw.BoxDecoration(border:pw.Border.all(color:pdf.PdfColors.grey400),borderRadius:pw.BorderRadius.circular(5)),
                child:pw.Column(crossAxisAlignment:pw.CrossAxisAlignment.stretch,children:[
                  pw.Text('${r['member_name']??'بدون عضو'} — ${labels[r['type']]??r['type']}',style:style(11)),
                  pw.Text('${money(r['amount'] as int,currency)} • ${jalali(DateTime.parse(r['date'] as String))}',style:style(10)),
                  if((r['note'] as String).isNotEmpty) pw.Text(r['note'] as String,style:style(9)),
                ]),
              )),
            ],
          ),
        ),
      ],
    ));
    await Printing.layoutPdf(onLayout:(format)=>doc.save());
  }
}
