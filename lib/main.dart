import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'data/app_database.dart';import 'screens/app_shell.dart';import 'services/security_service.dart';import 'services/legacy_fund_importer.dart';import 'services/javanan_fund_importer.dart';import 'services/theme_settings.dart';import 'widgets/global_app_controls.dart';
void main() { WidgetsFlutterBinding.ensureInitialized(); runApp(const SandoghYarApp()); }
class SandoghYarApp extends StatelessWidget{const SandoghYarApp({super.key});@override Widget build(BuildContext context)=>ValueListenableBuilder<ThemeMode>(valueListenable:ThemeSettings.mode,builder:(context,mode,_)=>ValueListenableBuilder<double>(valueListenable:ThemeSettings.fontScale,builder:(context,scale,_) {final light=ThemeData(useMaterial3:true,colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xFF147D72)),scaffoldBackgroundColor:const Color(0xFFF6F8F7),cardTheme:CardThemeData(color:Colors.white,elevation:0,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(18))));final dark=ThemeData(useMaterial3:true,brightness:Brightness.dark,colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xFF147D72),brightness:Brightness.dark));return MaterialApp(title:'صندوق‌یار',debugShowCheckedModeBanner:false,locale:const Locale('fa','IR'),supportedLocales:const [Locale('fa','IR')],localizationsDelegates:const [GlobalMaterialLocalizations.delegate,GlobalWidgetsLocalizations.delegate,GlobalCupertinoLocalizations.delegate],theme:light,darkTheme:dark,themeMode:mode,navigatorKey:GlobalAppControls.navigatorKey,builder:(context,child)=>MediaQuery(data:MediaQuery.of(context).copyWith(textScaler:TextScaler.linear(scale)),child:ValueListenableBuilder<bool>(valueListenable:GlobalAppControls.visible,builder:(context,show,_)=>show?Stack(fit:StackFit.expand,children:[child!,const Positioned(top:0,left:0,right:0,child:GlobalUndoBar()),const Positioned(left:0,right:0,bottom:0,child:GlobalNavigationBar())]):child!)),home:const IntroGate());}));}

const _introQuotes = <Map<String, String>>[
  {
    'text': 'مَنْ يَسَّرَ عَلَى مُعْسِرٍ يَسَّرَ اللَّهُ عَلَيْهِ فِي الدُّنْيَا وَالْآخِرَةِ',
    'translation': 'هر کس بر تنگدستی آسان بگیرد، خداوند در دنیا و آخرت بر او آسان می‌گیرد.',
    'source': 'پیامبر اکرم (ص) • صحیح مسلم، حدیث ۲۶۹۹',
  },
  {
    'text': 'مَنْ سَرَّهُ أَنْ يُنْجِيَهُ اللَّهُ مِنْ كُرَبِ يَوْمِ الْقِيَامَةِ فَلْيُنَفِّسْ عَنْ مُعْسِرٍ أَوْ يَضَعْ عَنْهُ',
    'translation': 'هر کس دوست دارد خدا او را از سختی‌های روز قیامت نجات دهد، به بدهکار تنگدست مهلت دهد یا از بدهی او بگذرد.',
    'source': 'پیامبر اکرم (ص) • صحیح مسلم، حدیث ۱۵۶۳',
  },
  {
    'text': 'وَإِنْ كَانَ ذُو عُسْرَةٍ فَنَظِرَةٌ إِلَىٰ مَيْسَرَةٍ',
    'translation': 'و اگر بدهکار در تنگدستی بود، تا هنگام گشایش به او مهلت دهید.',
    'source': 'قرآن کریم • سوره بقره، آیه ۲۸۰',
  },
  {
    'text': 'مَنْ ذَا الَّذِي يُقْرِضُ اللَّهَ قَرْضًا حَسَنًا فَيُضَاعِفَهُ لَهُ أَضْعَافًا كَثِيرَةً',
    'translation': 'کیست که به خدا وامی نیکو دهد تا خدا آن را برای او چندین برابر کند؟',
    'source': 'قرآن کریم • سوره بقره، آیه ۲۴۵',
  },
  {
    'text': 'مَنْ أَحَبَّ أَنْ يُظِلَّهُ اللَّهُ فِي ظِلِّهِ فَلْيُنْظِرْ مُعْسِرًا أَوْ لِيَضَعْ لَهُ',
    'translation': 'هر کس دوست دارد خداوند او را در پناه خود جای دهد، به بدهکار تنگدست مهلت دهد یا از بدهی او بگذرد.',
    'source': 'پیامبر اکرم (ص) • سنن ابن‌ماجه، حدیث ۲۴۱۹',
  },
];

class IntroGate extends StatefulWidget {
  const IntroGate({super.key});
  @override
  State<IntroGate> createState() => _IntroGateState();
}

class _IntroGateState extends State<IntroGate> {
  late final Map<String, String> quote;
  late final Future<Uint8List> iconBytes;
  bool ready = false;
  bool entered = false;

  @override
  void initState() {
    super.initState();
    quote = _introQuotes[Random.secure().nextInt(_introQuotes.length)];
    iconBytes = _loadIcon();
    _prepareApp();
  }

  Future<void> _prepareApp() async {
    try {
      await AppDatabase.instance.database;
      try {
        await LegacyFundImporter().importBundledIfNeeded();
      try { await JavananFundImporter().importBundledIfNeeded(); } catch (error) { debugPrint('Jawanan fund import failed: $error'); }
      } catch (error) {
        debugPrint('Legacy fund import failed: $error');
      }
      // Persist bundled Excel seed/import repairs as the initial baseline; user edits remain draft-only until Save.\n      await AppDatabase.instance.saveDraftChanges();\n      await ThemeSettings.load();
    } catch (error) {
      debugPrint('App initialization failed: $error');
    }
    if (mounted) setState(() => ready = true);
  }

  Future<Uint8List> _loadIcon() async {
    final encoded = await rootBundle.loadString('assets/images/sandogh_icon.png.base64');
    return Uint8List.fromList(base64Decode(encoded.trim()));
  }

  @override
  void dispose() { super.dispose(); }

  @override
  Widget build(BuildContext context) {
    if (entered) return const PinGate();
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xFF073E38), Color(0xFF0C6257), Color(0xFF102D3B)],
          ),
        ),
        child: Stack(
          children: [
            Positioned(top: -90, right: -65, child: _ornament(230)),
            Positioned(bottom: -110, left: -80, child: _ornament(270)),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 25, vertical: 22),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 430),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0xFFD8B66A), width: 1.5),
                            boxShadow: [BoxShadow(color: Colors.black.withOpacity(.22), blurRadius: 28, spreadRadius: 2)],
                          ),
                          child: ClipOval(
                            child: FutureBuilder<Uint8List>(
                              future: iconBytes,
                              builder: (context, snapshot) => snapshot.hasData
                                ? Image.memory(snapshot.data!, width: 126, height: 126, fit: BoxFit.cover)
                                : Container(
                                    width: 126, height: 126, color: const Color(0xFF0A5149),
                                    alignment: Alignment.center,
                                    child: const Icon(Icons.volunteer_activism, size: 72, color: Color(0xFFE7C77E)),
                                  ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        const Text('صندوق‌یار', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: .2)),
                        const SizedBox(height: 5),
                        Text('امانت‌داری، همدلی و گره‌گشایی', style: TextStyle(fontSize: 14, color: Colors.white.withOpacity(.78))),
                        const SizedBox(height: 28),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.fromLTRB(20, 23, 20, 19),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF9F4E8),
                            borderRadius: BorderRadius.circular(25),
                            border: Border.all(color: const Color(0xFFD8B66A), width: 1.2),
                            boxShadow: [BoxShadow(color: Colors.black.withOpacity(.18), blurRadius: 24, offset: const Offset(0, 10))],
                          ),
                          child: Column(
                            children: [
                              const Icon(Icons.format_quote_rounded, color: Color(0xFFB38A3D), size: 30),
                              const SizedBox(height: 8),
                              Text(quote['text']!, textAlign: TextAlign.center, textDirection: TextDirection.rtl,
                                style: const TextStyle(fontSize: 20, height: 1.9, fontWeight: FontWeight.w700, color: Color(0xFF174A42))),
                              const Padding(padding: EdgeInsets.symmetric(vertical: 13), child: Divider(color: Color(0xFFD8CBAF), height: 1)),
                              Text(quote['translation']!, textAlign: TextAlign.center, textDirection: TextDirection.rtl,
                                style: const TextStyle(fontSize: 16, height: 1.8, color: Color(0xFF394A45))),
                              const SizedBox(height: 12),
                              Text(quote['source']!, textAlign: TextAlign.center, textDirection: TextDirection.rtl,
                                style: const TextStyle(fontSize: 12, color: Color(0xFF9A7535), fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 28),
                        const Text('با هم، راهی برای امید و آرامش می‌سازیم', textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 14, color: Colors.white70, fontWeight: FontWeight.w500)),
                        const SizedBox(height: 22),
                        if (!ready)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: SizedBox(width: 28,height: 28,child: CircularProgressIndicator(strokeWidth: 2.5,color: Color(0xFFE3C27A))),
                          )
                        else
                          SizedBox(
                            width: 220,
                            height: 50,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFE3C27A),
                                foregroundColor: const Color(0xFF173F39),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                              onPressed: () => setState(() => entered = true),
                              icon: const Icon(Icons.login_rounded),
                              label: const Text('ورود به برنامه',style:TextStyle(fontSize:16,fontWeight:FontWeight.bold)),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _ornament(double size) => Container(
    width: size, height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: const Color(0x33E2C47D), width: 1.4),
    ),
  );
}

class PinGate extends StatefulWidget{const PinGate({super.key});@override State<PinGate> createState()=>_PinGateState();}
class _PinGateState extends State<PinGate>{bool? enabled;bool unlocked=false,bad=false;final pin=TextEditingController();@override void initState(){super.initState();SecurityService().isPinEnabled.then((v){if(mounted)setState((){enabled=v;unlocked=!v;});}).catchError((error){debugPrint('PIN status check failed; continuing without PIN: $error');if(mounted)setState((){enabled=false;unlocked=true;});});}@override void dispose(){pin.dispose();super.dispose();}@override Widget build(BuildContext context){if(enabled==null)return const Scaffold(body:Center(child:CircularProgressIndicator()));if(!enabled!||unlocked)return const AppShell();return Scaffold(body:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:360),child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.lock_outline,size:54),const SizedBox(height:18),const Text('ورود به صندوق‌یار',style:TextStyle(fontSize:21,fontWeight:FontWeight.bold)),const SizedBox(height:16),TextField(controller:pin,keyboardType:TextInputType.number,obscureText:true,decoration:InputDecoration(labelText:'رمز ورود',errorText:bad?'رمز واردشده صحیح نیست.':null),onSubmitted:(_)=>unlock()),const SizedBox(height:12),FilledButton(onPressed:unlock,child:const Text('ورود'))])))));}Future<void> unlock()async{final ok=await SecurityService().verifyPin(pin.text);if(mounted)setState((){unlocked=ok;bad=!ok;});if(ok)pin.clear();}}
