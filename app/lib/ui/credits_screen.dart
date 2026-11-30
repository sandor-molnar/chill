import 'package:flutter/material.dart';

import 'theme.dart';

/// "Köszönet" képernyő: a CC-BY licencű hangok szerzőit itt kell feltüntetni.
/// A lista a hanggyűjtéskor készülő licenc-táblázatból (assets/sounds/licenses.json) töltődik majd.
class CreditsScreen extends StatelessWidget {
  const CreditsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(),
      body: ListView(padding: const EdgeInsets.symmetric(horizontal: 20), children: [
        Text('Köszönet', style: tt.headlineMedium),
        const SizedBox(height: 12),
        Text('A Csend ingyenes, és csak szabadon felhasználható hangokat használ.', style: tt.bodyMedium),
        const Section('Kódból generált hangok'),
        Text('Fehér, rózsaszín és barna zaj, szél, ventilátor, eső: a Csend saját hangmotorja állítja elő őket, élőben.', style: tt.bodySmall),
        const Section('Felvételek'),
        Text('A felvétel-alapú hangok (Freesound CC0 / CC-BY, Sonniss GDC) szerzői itt jelennek meg, amint bekerülnek az appba.', style: tt.bodySmall),
      ]),
    );
  }
}
