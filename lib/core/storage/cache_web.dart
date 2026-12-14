import 'package:shared_preferences/shared_preferences.dart';

import 'cache.dart';

Future<Cache> openCache() async =>
    BrowserCache(await SharedPreferences.getInstance());
