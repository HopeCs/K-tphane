import 'package:flutter/material.dart';
import '../data/repo.dart';
import 'brand.dart';
import 'common.dart';
import 'theme.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final u = TextEditingController(), p = TextEditingController();
  final pFocus = FocusNode();
  bool busy = false;

  Future<void> _login() async {
    if (busy) return;
    setState(() => busy = true);
    final ok = await Repo.i.login(u.text, p.text);
    if (!mounted) return;
    setState(() => busy = false);
    if (!ok) {
      p.clear();
      pFocus.requestFocus();
      return toast(context, 'Kullanıcı adı veya şifre hatalı.', error: true);
    }
    session.login(u.text.trim().toLowerCase());
  }

  @override
  void dispose() {
    u.dispose();
    p.dispose();
    pFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AuthLayout(
          child: SizedBox(
            width: 380,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Icon(Icons.local_library, size: 56, color: Brand.green),
              const SizedBox(height: 8),
              Text('Kütüphane Programı', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 6),
              const Text('Yönetici girişi', textAlign: TextAlign.center),
              const SizedBox(height: 20),
              Labeled('Kullanıcı adı', u, width: 380, autofocus: true, onSubmitted: (_) => pFocus.requestFocus()),
              const SizedBox(height: 10),
              TextField(controller: p, focusNode: pFocus, obscureText: true, onSubmitted: (_) => _login(), decoration: const InputDecoration(labelText: 'Şifre', isDense: true, border: OutlineInputBorder())),
              const SizedBox(height: 16),
              FilledButton(onPressed: busy ? null : _login, child: const Text('Giriş')),
            ]),
          ),
        );
}


/// Sol yeşil panel: Atatürk fotoğrafı, imza, söz, bayrak. Dar ekranda gizlenir.
class BrandPanel extends StatelessWidget {
  const BrandPanel({super.key});
  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Brand.greenDeep, Brand.green])),
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const MebLogo(size: 70),
          const SizedBox(height: 8),
          const Text('T.C. MİLLÎ EĞİTİM BAKANLIĞI', style: TextStyle(color: Colors.white70, letterSpacing: 1.2, fontSize: 12)),
          const SizedBox(height: 22),
          const AtaturkPortrait(size: 190),
          const SizedBox(height: 14),
          const AtaturkSignature(height: 56, color: Colors.white),
          const SizedBox(height: 14),
          const Text('“Hayatta en hakiki mürşit ilimdir, fendir.”', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 15, fontStyle: FontStyle.italic)),
          const SizedBox(height: 24),
          const TurkishFlag(height: 46),
        ]),
      );
}

class AuthLayout extends StatelessWidget {
  const AuthLayout({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Scaffold(
        body: LayoutBuilder(builder: (_, c) {
          final wide = c.maxWidth > 820;
          return Row(children: [
            if (wide) const Expanded(flex: 5, child: BrandPanel()),
            Expanded(flex: 6, child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: child))),
          ]);
        }),
      );
}
