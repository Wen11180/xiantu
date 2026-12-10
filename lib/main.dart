import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/xiantu_app.dart';
import 'core/assets/art_asset_registry.dart';
import 'data/repositories/shared_prefs_cultivation_repository.dart';
import 'data/sources/simulated_movement_source.dart';
import 'state/xiantu_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final ArtAssetRegistry assetRegistry = await ArtAssetRegistry.loadFromBundle();

  final XiantuController controller = XiantuController(
    repository: SharedPrefsCultivationRepository(prefs),
    movementSource: SimulatedMovementSource(),
    assetRegistry: assetRegistry,
  );
  await controller.initialize();

  runApp(XiantuApp(controller: controller));
}
