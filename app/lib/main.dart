import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'audio/media_handler.dart';
import 'audio/player.dart';
import 'model/session_store.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light.copyWith(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: C.bg,
  ));
  await SessionStore.instance.load();
  await CsendPlayer.instance.init();
  await CsendAudioHandler.create(CsendPlayer.instance, SessionStore.instance);
  runApp(const CsendApp());
}

class CsendApp extends StatelessWidget {
  const CsendApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Csend',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: const HomeScreen(),
      );
}
