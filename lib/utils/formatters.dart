import 'package:intl/intl.dart';
import 'package:shamsi_date/shamsi_date.dart';
String faDigits(String s){const en='0123456789',fa='۰۱۲۳۴۵۶۷۸۹';for(var i=0;i<10;i++){s=s.replaceAll(en[i],fa[i]);}return s;}
String money(num n,String currency)=>'${faDigits(NumberFormat('#,##0','en_US').format(n))} $currency';
String jalali(DateTime d){final j=Gregorian.fromDateTime(d).toJalali();return faDigits('${j.year}/${j.month.toString().padLeft(2,'0')}/${j.day.toString().padLeft(2,'0')}');}
const labels={'share':'سهم ماهانه','opening_share':'مانده قبلی سهم','opening_loan':'مانده اولیه وام','donation':'نذر حضرت مهدی (عج)','opening_saving':'موجودی ابتدای دوره','opening_balance':'موجودی ابتدای دوره صندوق','saving_in':'واریز پس‌انداز','saving_out':'برداشت پس‌انداز','grant':'بلاعوض','loan_payment':'پرداخت قسط وام','loan_given':'پرداخت وام','adjustment_in':'اصلاحیه افزایشی','adjustment_out':'اصلاحیه کاهشی'};
