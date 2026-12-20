import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
class ThemeSettings {
 static final ValueNotifier<ThemeMode> mode=ValueNotifier(ThemeMode.system);
 static final ValueNotifier<double> fontScale=ValueNotifier(1.0);
 static Future<void> load() async { final p=await SharedPreferences.getInstance(); final v=p.getString('theme_mode')??'system'; mode.value=switch(v){'light'=>ThemeMode.light,'dark'=>ThemeMode.dark,_=>ThemeMode.system}; fontScale.value=(p.getDouble('font_scale')??1.0).clamp(0.85,1.50).toDouble(); }
 static Future<void> set(ThemeMode value) async { mode.value=value; final p=await SharedPreferences.getInstance(); await p.setString('theme_mode',switch(value){ThemeMode.light=>'light',ThemeMode.dark=>'dark',_=>'system'}); }
 static Future<void> setFontScale(double value) async { final scale=value.clamp(0.85,1.50).toDouble(); fontScale.value=scale; final p=await SharedPreferences.getInstance(); await p.setDouble('font_scale',scale); }
}
