import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wallet/app/app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // The home screen's header and buttons do not fit a phone on its side.
  unawaited(SystemChrome.setPreferredOrientations([.portraitUp]));
  runApp(const ProviderScope(child: GnowtWalletApp()));
}
