import 'package:intl/intl.dart';
import 'package:shamsi_date/shamsi_date.dart';

String faDigits(String s){const en='0123456789',fa='۰۱۲۳۴۵۶۷۸۹';for(var i=0;i<10;i++){s=s.replaceAll(en[i],fa[i]);}return s;}
String money(num n,String currency)=>'${faDigits(NumberFormat('#,##0','en_US').format(n))} $currency';
String jalali(DateTime d){final j=Gregorian.fromDateTime(d).toJalali();return faDigits('${j.year}/${j.month.toString().padLeft(2,'0')}/${j.day.toString().padLeft(2,'0')}');}

DateTime? parseLegacyDate(String? value){
 if(value==null||value.trim().isEmpty)return null;
 var raw=value.trim();
 const fa='۰۱۲۳۴۵۶۷۸۹',ar='٠١٢٣٤٥٦٧٨٩',en='0123456789';
 for(var i=0;i<10;i++){raw=raw.replaceAll(fa[i],en[i]).replaceAll(ar[i],en[i]);}
 final iso=DateTime.tryParse(raw);
 if(iso!=null)return iso;
 final jalaliIso=RegExp('^(1[234][0-9]{2})[-/]([0-9]{1,2})[-/]([0-9]{1,2})').firstMatch(raw);
 if(jalaliIso!=null){try{return Jalali(int.parse(jalaliIso.group(1)!),int.parse(jalaliIso.group(2)!),int.parse(jalaliIso.group(3)!)).toDateTime();}catch(_){return null;}}
 final normalized=raw.replaceAll('‌','').replaceAll(' ','').replaceAll('ك','ک').replaceAll('ي','ی');
 const months={'فروردین':1,'اردیبهشت':2,'خرداد':3,'تیر':4,'مرداد':5,'شهریور':6,'مهر':7,'آبان':8,'آذر':9,'دی':10,'بهمن':11,'اسفند':12};
 final monthPattern=months.keys.map(RegExp.escape).join('|');
 final m=RegExp('(اول|[0-9]{1,2})($monthPattern)([0-9]{2,4})?').firstMatch(normalized);
 if(m==null)return null;
 final day=m.group(1)=='اول'?1:int.tryParse(m.group(1)!);
 final month=months[m.group(2)];
 if(day==null||month==null)return null;
 final y=m.group(3);
 final today=Gregorian.fromDateTime(DateTime.now()).toJalali();
 var year=today.year;
 if(y!=null){year=int.parse(y);if(y.length==2)year+=year>=90?1300:1400;if(y.length==3)year+=1000;}
 else if(month>today.month)year--;
 try{
  var j=Jalali(year,month,day);
  if(j.year>today.year||(j.year==today.year&&(j.month>today.month||(j.month==today.month&&j.day>today.day))))j=Jalali(j.year-1,j.month,j.day);
  return j.toDateTime();
 }catch(_){return null;}
}

const labels={'share':'سهم ماهانه','opening_share':'مانده قبلی سهم','opening_loan':'مانده اولیه وام','donation':'نذر حضرت مهدی (عج)','opening_saving':'موجودی ابتدای دوره','opening_balance':'موجودی ابتدای دوره صندوق','saving_in':'واریز پس‌انداز','saving_out':'برداشت پس‌انداز','grant':'بلاعوض','loan_payment':'پرداخت قسط وام','loan_given':'پرداخت وام','adjustment_in':'اصلاحیه افزایشی','adjustment_out':'اصلاحیه کاهشی'};
).firstMatch(raw);
 if(jalaliIso!=null){try{return Jalali(int.parse(jalaliIso.group(1)!),int.parse(jalaliIso.group(2)!),int.parse(jalaliIso.group(3)!)).toDateTime();}catch(_){return null;}}
 final normalized=raw.replaceAll('‌','').replaceAll(' ','').replaceAll('ك','ک').replaceAll('ي','ی');
 const months={'فروردین':1,'اردیبهشت':2,'خرداد':3,'تیر':4,'مرداد':5,'شهریور':6,'مهر':7,'آبان':8,'آذر':9,'دی':10,'بهمن':11,'اسفند':12};
 final monthPattern=months.keys.map(RegExp.escape).join('|');
 final m=RegExp('(اول|[0-9]{1,2})($monthPattern)([0-9]{2,4})?').firstMatch(normalized);
 if(m==null)return null;
 final day=m.group(1)=='اول'?1:int.tryParse(m.group(1)!);
 final month=months[m.group(2)];
 if(day==null||month==null)return null;
 final y=m.group(3);
 final today=Gregorian.fromDateTime(DateTime.now()).toJalali();
 var year=today.year;
 if(y!=null){year=int.parse(y);if(y.length==2)year+=year>=90?1300:1400;if(y.length==3)year+=1000;}
 else if(month>today.month)year--;
 try{
  var j=Jalali(year,month,day);
  if(j.year>today.year||(j.year==today.year&&(j.month>today.month||(j.month==today.month&&j.day>today.day))))j=Jalali(j.year-1,j.month,j.day);
  return j.toDateTime();
 }catch(_){return null;}
}

const labels={'share':'سهم ماهانه','opening_share':'مانده قبلی سهم','opening_loan':'مانده اولیه وام','donation':'نذر حضرت مهدی (عج)','opening_saving':'موجودی ابتدای دوره','opening_balance':'موجودی ابتدای دوره صندوق','saving_in':'واریز پس‌انداز','saving_out':'برداشت پس‌انداز','grant':'بلاعوض','loan_payment':'پرداخت قسط وام','loan_given':'پرداخت وام','adjustment_in':'اصلاحیه افزایشی','adjustment_out':'اصلاحیه کاهشی'};
