import 'package:flutter/material.dart';

/// Icons are stored by key (not code point) so the icon font can be
/// tree-shaken and the database stays readable. Only Material icons are used,
/// which removed five third-party icon font packages from the APK.
const Map<String, IconData> kIcons = {
  // general
  'category': Icons.category_rounded,
  'more': Icons.more_horiz_rounded,
  'star': Icons.star_rounded,
  'tag': Icons.sell_rounded,
  // food
  'restaurant': Icons.restaurant_rounded,
  'fastfood': Icons.fastfood_rounded,
  'local_bar': Icons.local_bar_rounded,
  'coffee': Icons.local_cafe_rounded,
  'grocery': Icons.local_grocery_store_rounded,
  'bakery': Icons.bakery_dining_rounded,
  // transport
  'commute': Icons.commute_rounded,
  'car': Icons.directions_car_rounded,
  'fuel': Icons.local_gas_station_rounded,
  'parking': Icons.local_parking_rounded,
  'build': Icons.build_rounded,
  'taxi': Icons.local_taxi_rounded,
  'bus': Icons.directions_bus_rounded,
  'train': Icons.train_rounded,
  'flight': Icons.flight_rounded,
  'bike': Icons.pedal_bike_rounded,
  // personal development
  'school': Icons.school_rounded,
  'business': Icons.business_center_rounded,
  'work': Icons.work_rounded,
  'trending_up': Icons.trending_up_rounded,
  'book': Icons.menu_book_rounded,
  'person': Icons.person_rounded,
  // shopping
  'shopping_cart': Icons.shopping_cart_rounded,
  'shopping_bag': Icons.shopping_bag_rounded,
  'checkroom': Icons.checkroom_rounded,
  'watch': Icons.watch_rounded,
  'devices': Icons.devices_rounded,
  'diamond': Icons.diamond_rounded,
  // entertainment
  'celebration': Icons.celebration_rounded,
  'movie': Icons.movie_rounded,
  'games': Icons.sports_esports_rounded,
  'music': Icons.music_note_rounded,
  'travel': Icons.luggage_rounded,
  'subscriptions': Icons.subscriptions_rounded,
  // home
  'home': Icons.home_rounded,
  'pets': Icons.pets_rounded,
  'chair': Icons.chair_rounded,
  'handyman': Icons.handyman_rounded,
  'key': Icons.key_rounded,
  'cleaning': Icons.cleaning_services_rounded,
  // bills
  'receipt': Icons.receipt_long_rounded,
  'bolt': Icons.bolt_rounded,
  'wifi': Icons.wifi_rounded,
  'phone': Icons.smartphone_rounded,
  'water': Icons.water_drop_rounded,
  'gas': Icons.local_fire_department_rounded,
  'tv': Icons.tv_rounded,
  // health
  'health': Icons.health_and_safety_rounded,
  'sports': Icons.sports_soccer_rounded,
  'fitness': Icons.fitness_center_rounded,
  'insurance': Icons.verified_user_rounded,
  'doctor': Icons.medical_services_rounded,
  'medicine': Icons.medication_rounded,
  'spa': Icons.spa_rounded,
  // gifts
  'volunteer': Icons.volunteer_activism_rounded,
  'gift': Icons.card_giftcard_rounded,
  'favorite': Icons.favorite_rounded,
  'church': Icons.church_rounded,
  'groups': Icons.groups_rounded,
  // kids
  'child': Icons.child_care_rounded,
  'toys': Icons.toys_rounded,
  'stroller': Icons.stroller_rounded,
  'baby': Icons.baby_changing_station_rounded,
  'backpack': Icons.backpack_rounded,
  // money
  'payments': Icons.payments_rounded,
  'wallet': Icons.account_balance_wallet_rounded,
  'bank': Icons.account_balance_rounded,
  'card': Icons.credit_card_rounded,
  'savings': Icons.savings_rounded,
  'money': Icons.attach_money_rounded,
  'redeem': Icons.redeem_rounded,
  'work_history': Icons.work_history_rounded,
  'percent': Icons.percent_rounded,
  'currency_exchange': Icons.currency_exchange_rounded,
  'add_card': Icons.add_card_rounded,
};

IconData iconFor(String? key) => kIcons[key] ?? Icons.category_rounded;

/// Palette offered when choosing category/account colors.
const List<int> kPalette = [
  0xFFE57373,
  0xFFF06292,
  0xFFBA68C8,
  0xFF9575CD,
  0xFF7986CB,
  0xFF64B5F6,
  0xFF4FC3F7,
  0xFF4DD0E1,
  0xFF4DB6AC,
  0xFF81C784,
  0xFFAED581,
  0xFFDCE775,
  0xFFFFD54F,
  0xFFFFB74D,
  0xFFFF8A65,
  0xFFA1887F,
  0xFF90A4AE,
  0xFF5C6BC0,
];
