import 'package:shamsi_date/shamsi_date.dart';
const jalaliMonths=['فروردین','اردیبهشت','خرداد','تیر','مرداد','شهریور','مهر','آبان','آذر','دی','بهمن','اسفند'];
const hijriMonths=['محرم','صفر','ربیع‌الاول','ربیع‌الثانی','جمادی‌الاول','جمادی‌الثانی','رجب','شعبان','رمضان','شوال','ذیقعده','ذیحجه'];
class ReportPeriod { final DateTime start; final DateTime endExclusive; final String label; const ReportPeriod(this.start,this.endExclusive,this.label); }
int _islamicJdn(int y,int m,int d)=>d+(29.5*(m-1)).ceil()+(y-1)*354+(3+11*y)~/30+1948439;
DateTime _gregorianFromJdn(int j){final a=j+32044;final b=(4*a+3)~/146097;final c=a-(146097*b)~/4;final d=(4*c+3)~/1461;final e=c-(1461*d)~/4;final m=(5*e+2)~/153;return DateTime(100*b+d-4800+m~/10,m+3-12*(m~/10),e-(153*m+2)~/5+1);}
ReportPeriod jalaliReportPeriod(int y,int m){final a=Jalali(y,m,1).toDateTime();final b=m==12?Jalali(y+1,1,1).toDateTime():Jalali(y,m+1,1).toDateTime();return ReportPeriod(a,b,'${jalaliMonths[m-1]} $y');}
ReportPeriod hijriReportPeriod(int y,int m){final a=_gregorianFromJdn(_islamicJdn(y,m,1));final b=m==12?_gregorianFromJdn(_islamicJdn(y+1,1,1)):_gregorianFromJdn(_islamicJdn(y,m+1,1));return ReportPeriod(a,b,'${hijriMonths[m-1]} $y قمری');}