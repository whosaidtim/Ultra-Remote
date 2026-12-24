import 'dart:math' as math;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'all_material_icons.dart';

/// Ein auswählbares Symbol mit Schlüssel und deutscher Bezeichnung.
class IconOption {
  final String key;
  final IconData icon;
  final String label;

  /// Zusätzliche Suchbegriffe für die Symbolauswahl: fremdsprachige
  /// Entsprechungen und Synonyme zur Bezeichnung (z. B. 'power' und
  /// 'einschalten' zum Ein/Aus-Symbol). Damit ist jedes kuratierte Symbol
  /// auf Deutsch und Englisch findbar. Leer bei den generierten
  /// Material-Symbolen; dort hilft zusätzlich die Stamm-Tabelle in
  /// `filterIconOptions` (siehe `icon_picker.dart`).
  final List<String> searchTerms;

  const IconOption(
    this.key,
    this.icon,
    this.label, {
    this.searchTerms = const <String>[],
  });
}

/// Eine Kategorie der Fullscreen-Symbolauswahl (Reiter über dem Raster).
///
/// [id] ist der stabile Schlüssel für die Zugehörigkeitsregeln in
/// [IconCatalog] (z. B. `beleuchtung`); die Kategorie mit der ID
/// `alle` ([IconCatalog.allCategoryId]) filtert nicht und ist immer
/// sichtbar. [label] ist die deutsche Anzeige im Reiter, [icon] das
/// Reiter-Symbol.
class IconCategory {
  final String id;
  final String label;
  final IconData icon;

  const IconCategory({
    required this.id,
    required this.label,
    required this.icon,
  });
}

/// Zuordnung von Symbolschlüsseln (in Datenbank und Import gespeichert) zu
/// Material-Symbolen sowie Auswahllisten für Dialoge.
class IconCatalog {
  static const Map<String, IconData> _icons = <String, IconData>{
    // Räume
    'sofa': Icons.weekend,
    'living_room': Icons.weekend,
    'bedroom': Icons.bed,
    'kitchen': Icons.kitchen,
    'bath': Icons.bathtub,
    'kids': Icons.child_care,
    'office': Icons.desk,
    'dining': Icons.dining,
    'garage': Icons.garage,
    'garden': Icons.yard,
    'basement': Icons.warehouse,
    'hallway': Icons.door_front_door,
    'balcony': Icons.balcony,
    'other': Icons.meeting_room,
    'room': Icons.meeting_room,
    'wc': Icons.wc,
    'attic': Icons.roofing,
    'workshop': Icons.handyman,
    'terrace': Icons.deck,
    'sauna': Icons.hot_tub,
    'fitness_room': Icons.fitness_center,
    'playroom': Icons.toys,
    'guest_room': Icons.single_bed,
    'wardrobe': Icons.checkroom,
    'laundry_room': Icons.local_laundry_service,
    'study': Icons.business_center,
    'stairwell': Icons.stairs,
    'party_room': Icons.nightlife,
    'bar': Icons.local_bar,
    'library': Icons.local_library,
    'studio': Icons.palette,
    'music_room': Icons.library_music,
    'tech_room': Icons.electrical_services,
    'storage_room': Icons.inventory_2,
    'entrance': Icons.door_sliding,
    'pool': Icons.pool,
    'holiday_home': Icons.cottage,
    'hut': Icons.cabin,
    'apartment': Icons.apartment,
    'house': Icons.house,
    'fireplace_room': Icons.fireplace,
    'pantry': Icons.inventory,
    'hobby_room': Icons.brush,
    'baby_room': Icons.baby_changing_station,
    'bike_room': Icons.directions_bike,
    'wine_cellar': Icons.wine_bar,
    'courtyard': Icons.park,
    'parents_bedroom': Icons.king_bed,
    'winter_garden': Icons.sunny,

    // Geräte
    'tv': Icons.tv,
    'remote': Icons.settings_remote,
    'speaker': Icons.speaker,
    'receiver': Icons.surround_sound,
    'projector': Icons.videocam,
    'ac': Icons.ac_unit,
    'streaming': Icons.live_tv,
    'fan': Icons.wind_power,
    'light': Icons.lightbulb,
    'soundbar': Icons.speaker_group,
    'cd_player': Icons.album,
    'dvd_player': Icons.disc_full,
    'headphones': Icons.headphones,
    'radio': Icons.radio,
    'camera': Icons.photo_camera,
    'console': Icons.videogame_asset,
    'monitor': Icons.monitor,
    'computer': Icons.computer,
    'printer': Icons.print,
    'smart_hub': Icons.hub,
    'thermostat': Icons.thermostat,
    'heater': Icons.heat_pump,
    'air_purifier': Icons.air,
    'humidifier': Icons.water_drop,
    'vacuum': Icons.cleaning_services,
    'washing_machine': Icons.wash,
    'dryer': Icons.dry,
    'stove': Icons.countertops,
    'microwave': Icons.microwave,
    'doorbell': Icons.doorbell,
    'smart_lock': Icons.fingerprint,
    'blinds': Icons.blinds_closed,
    'headset': Icons.headset,
    'microphone': Icons.mic,
    'smartphone': Icons.smartphone,
    'tablet': Icons.tablet,
    'smartwatch': Icons.watch,
    'charger': Icons.battery_charging_full,
    'antenna': Icons.cell_tower,
    'satellite_receiver': Icons.satellite_alt,
    'router': Icons.router,
    'coffee_machine': Icons.coffee_maker,

    // Tasten
    'power': Icons.power_settings_new,
    'vol_up': Icons.volume_up,
    'vol_dn': Icons.volume_down,
    'mute': Icons.volume_off,
    'ch_up': Icons.keyboard_double_arrow_up,
    'ch_dn': Icons.keyboard_double_arrow_down,
    'up': Icons.keyboard_arrow_up,
    'down': Icons.keyboard_arrow_down,
    'left': Icons.keyboard_arrow_left,
    'right': Icons.keyboard_arrow_right,
    'ok': Icons.check_circle_outline,
    'home': Icons.home,
    'back': Icons.arrow_back,
    'menu': Icons.menu,
    'exit': Icons.logout,
    'info': Icons.info_outline,
    'input': Icons.input,
    'settings': Icons.settings,
    'play': Icons.play_arrow,
    'pause': Icons.pause,
    'stop': Icons.stop,
    'rewind': Icons.fast_rewind,
    'forward': Icons.fast_forward,
    'record': Icons.fiber_manual_record,
    'guide': Icons.event_note,
    'text': Icons.text_fields,
    'subtitle': Icons.closed_caption,
    'key': Icons.touch_app,
    'num_1': Icons.looks_one,
    'num_2': Icons.looks_two,
    'num_3': Icons.looks_3,
    'num_4': Icons.looks_4,
    'num_5': Icons.looks_5,
    'num_6': Icons.looks_6,
    'num_7': Icons.filter_7,
    'num_8': Icons.filter_8,
    'num_9': Icons.filter_9,
    'numpad': Icons.numbers,
    'voice_control': Icons.mic_none,
    'mic_off': Icons.mic_off,
    'audiotrack': Icons.audiotrack,
    'language': Icons.language,
    'zoom_in': Icons.zoom_in,
    'zoom_out': Icons.zoom_out,
    'page_up': Icons.expand_less,
    'page_down': Icons.expand_more,
    'skip_next': Icons.skip_next,
    'skip_prev': Icons.skip_previous,
    'next': Icons.arrow_forward,
    'search': Icons.search,
    'adjust': Icons.tune,
    'epg': Icons.list,
    'article': Icons.article,
    'bookmark': Icons.bookmark,
    'timer': Icons.timer,
    'timer_15m': Icons.timer_outlined,
    'timer_30m': Icons.timer_outlined,
    'timer_60m': Icons.timer_outlined,
    'timer_90m': Icons.timer_outlined,
    'timer_2h': Icons.timer_outlined,
    'timer_4h': Icons.timer_outlined,
    'timer_6h': Icons.timer_outlined,
    'timer_8h': Icons.timer_outlined,
    'clock': Icons.access_time,
    'brightness_up': Icons.brightness_high,
    'brightness_down': Icons.brightness_low,
    // Eigene Glyphen ohne Material-Entsprechung (siehe
    // `customIconWidget`): Hier ist nur ein Platzhalter-`IconData` für
    // alle Nicht-Widget-Pfade (`iconFor`/`keyIcon`) hinterlegt.
    'sun_plus': Icons.wb_sunny,
    'sun_minus': Icons.wb_sunny,
    'kelvin_plus': Icons.wb_sunny,
    'kelvin_minus': Icons.ac_unit_outlined,
    'string_lights': Icons.lightbulb_outline,
    'led_strip': Icons.linear_scale,
    'led_strip_variant': Icons.linear_scale,
    'pine_tree': Icons.lightbulb_outline,
    'floor_lamp': Icons.lightbulb_outline,
    'desk_lamp': Icons.lightbulb_outline,
    'ceiling_light': Icons.lightbulb_outline,
    'ceiling_light_multiple': Icons.lightbulb_outline,
    'table_lamp': Icons.lightbulb_outline,
    'lightbulb_on': Icons.lightbulb_outline,
    'lightbulb_off': Icons.lightbulb_outline,
    'lightbulb_night': Icons.lightbulb_outline,
    'lightbulb_group': Icons.lightbulb_outline,
    'led_on': Icons.lightbulb_outline,
    'led_off': Icons.lightbulb_outline,
    'led_outline': Icons.lightbulb_outline,
    'led_variant_on': Icons.lightbulb_outline,
    'led_variant_off': Icons.lightbulb_outline,
    'spotlight': Icons.lightbulb_outline,
    'wall_sconce': Icons.lightbulb_outline,
    'track_light': Icons.lightbulb_outline,
    'contrast': Icons.contrast,
    'dark_mode': Icons.dark_mode,
    'light_mode': Icons.light_mode,
    'fullscreen': Icons.fullscreen,
    'screenshot': Icons.screenshot,
    'red': Icons.circle,
    'green': Icons.circle,
    'yellow': Icons.circle,
    'blue': Icons.circle,
    'help': Icons.help,
    'bluetooth': Icons.bluetooth,
    'wifi': Icons.wifi,
    'battery': Icons.battery_full,
    'lock_closed': Icons.lock_outline,
    'lock_open': Icons.lock_open,
    'repeat': Icons.repeat,
    'more': Icons.more_horiz,
    'subtitle_off': Icons.closed_caption_off,
    'play_pause': Icons.play_circle_outline,
    'quiet': Icons.volume_mute,

    // Makros
    'movie': Icons.movie,
    'night': Icons.nightlight,
    'music': Icons.music_note,
    'game': Icons.sports_esports,
    'coffee': Icons.coffee,
    'bedtime': Icons.bedtime,
    'celebration': Icons.celebration,
    'bolt': Icons.bolt,
    'star': Icons.star,
    'favorite': Icons.favorite,
    'energy': Icons.eco,
    'heart': Icons.favorite_border,
    'reading': Icons.menu_book,
    'work': Icons.work,
    'relax': Icons.spa,
    'travel': Icons.flight,
    'car': Icons.directions_car,
    'meditation': Icons.self_improvement,
    'alarm_clock': Icons.alarm,
    'rocket': Icons.rocket_launch,
    'podcast': Icons.podcasts,
    'photo': Icons.image,
    'cooking': Icons.restaurant,
    'shower': Icons.shower,
    'sport': Icons.sports,
    'weather': Icons.cloud,
    'focus': Icons.gps_fixed,
    'shopping': Icons.shopping_cart,
    'learn': Icons.school,
    'pets': Icons.pets,
    'health': Icons.healing,
    'sunrise': Icons.wb_sunny,
    'laptop': Icons.laptop,
    'friends': Icons.people,
    'ambience': Icons.auto_awesome,
    'call': Icons.call,
    'welcome_home': Icons.home_work,
  };

  static const List<IconOption> roomIcons = <IconOption>[
    IconOption(
      'sofa',
      Icons.weekend,
      'Wohnzimmer',
      searchTerms: ['living room', 'sofa', 'couch', 'weekend'],
    ),
    IconOption(
      'bedroom',
      Icons.bed,
      'Schlafzimmer',
      searchTerms: ['bedroom', 'bed', 'sleeping room', 'schlafen'],
    ),
    IconOption(
      'kitchen',
      Icons.kitchen,
      'Küche',
      searchTerms: ['kitchen', 'cooking', 'kochen'],
    ),
    IconOption(
      'dining',
      Icons.dining,
      'Esszimmer',
      searchTerms: ['dining room', 'dining', 'eating', 'essen'],
    ),
    IconOption(
      'bath',
      Icons.bathtub,
      'Badezimmer',
      searchTerms: ['bathroom', 'bath', 'bathtub', 'bad'],
    ),
    IconOption(
      'kids',
      Icons.child_care,
      'Kinderzimmer',
      searchTerms: ['kids room', 'children', 'child care', 'kinder'],
    ),
    IconOption(
      'office',
      Icons.desk,
      'Büro',
      searchTerms: ['office', 'desk', 'work', 'arbeit'],
    ),
    IconOption(
      'basement',
      Icons.warehouse,
      'Keller',
      searchTerms: ['basement', 'cellar', 'warehouse'],
    ),
    IconOption(
      'garage',
      Icons.garage,
      'Garage',
      searchTerms: ['garage', 'carport', 'car', 'auto'],
    ),
    IconOption(
      'balcony',
      Icons.balcony,
      'Balkon',
      searchTerms: ['balcony', 'loggia'],
    ),
    IconOption('garden', Icons.yard, 'Garten', searchTerms: ['garden', 'yard']),
    IconOption(
      'hallway',
      Icons.door_front_door,
      'Flur',
      searchTerms: ['hallway', 'corridor', 'entrance hall', 'flur'],
    ),
    IconOption(
      'other',
      Icons.meeting_room,
      'Sonstiges',
      searchTerms: ['other', 'miscellaneous', 'room', 'allgemein'],
    ),
    IconOption(
      'wc',
      Icons.wc,
      'WC',
      searchTerms: ['wc', 'toilet', 'toilette', 'klo'],
    ),
    IconOption(
      'attic',
      Icons.roofing,
      'Dachboden',
      searchTerms: ['attic', 'loft', 'roof', 'dachboden', 'dach'],
    ),
    IconOption(
      'workshop',
      Icons.handyman,
      'Werkstatt',
      searchTerms: ['workshop', 'handyman', 'werkzeug', 'bastelraum'],
    ),
    IconOption(
      'terrace',
      Icons.deck,
      'Terrasse',
      searchTerms: ['terrace', 'deck', 'patio'],
    ),
    IconOption(
      'sauna',
      Icons.hot_tub,
      'Sauna',
      searchTerms: ['sauna', 'hot tub', 'whirlpool', 'wellness'],
    ),
    IconOption(
      'fitness_room',
      Icons.fitness_center,
      'Fitnessraum',
      searchTerms: [
        'fitness room',
        'gym',
        'fitness center',
        'training',
        'sport',
      ],
    ),
    IconOption(
      'playroom',
      Icons.toys,
      'Spielzimmer',
      searchTerms: ['playroom', 'toys', 'play', 'spiele', 'spielzeug'],
    ),
    IconOption(
      'guest_room',
      Icons.single_bed,
      'Gästezimmer',
      searchTerms: ['guest room', 'guest bed', 'single bed', 'gästezimmer'],
    ),
    IconOption(
      'wardrobe',
      Icons.checkroom,
      'Ankleide',
      searchTerms: [
        'wardrobe',
        'changing room',
        'dressing room',
        'umkleide',
        'kleidung',
      ],
    ),
    IconOption(
      'laundry_room',
      Icons.local_laundry_service,
      'Waschküche',
      searchTerms: [
        'laundry room',
        'laundry',
        'washing room',
        'waschküche',
        'waschraum',
      ],
    ),
    IconOption(
      'study',
      Icons.business_center,
      'Arbeitszimmer',
      searchTerms: ['study', 'office', 'desk', 'work room', 'arbeitszimmer'],
    ),
    IconOption(
      'stairwell',
      Icons.stairs,
      'Treppenhaus',
      searchTerms: [
        'stairwell',
        'stairs',
        'staircase',
        'treppe',
        'treppenhaus',
      ],
    ),
    IconOption(
      'party_room',
      Icons.nightlife,
      'Partyraum',
      searchTerms: ['party room', 'nightlife', 'party', 'feier'],
    ),
    IconOption(
      'bar',
      Icons.local_bar,
      'Bar',
      searchTerms: ['bar', 'pub', 'kneipe', 'theke'],
    ),
    IconOption(
      'library',
      Icons.local_library,
      'Bibliothek',
      searchTerms: ['library', 'books', 'bücher', 'lesen', 'bibliothek'],
    ),
    IconOption(
      'studio',
      Icons.palette,
      'Atelier',
      searchTerms: ['studio', 'atelier', 'palette', 'kunst', 'malzimmer'],
    ),
    IconOption(
      'music_room',
      Icons.library_music,
      'Musikzimmer',
      searchTerms: ['music room', 'music', 'musikzimmer', 'musik'],
    ),
    IconOption(
      'tech_room',
      Icons.electrical_services,
      'Technikraum',
      searchTerms: [
        'tech room',
        'technology',
        'electrical',
        'technik',
        'server',
      ],
    ),
    IconOption(
      'storage_room',
      Icons.inventory_2,
      'Abstellraum',
      searchTerms: [
        'storage room',
        'storage',
        'inventory',
        'lager',
        'abstellraum',
      ],
    ),
    IconOption(
      'entrance',
      Icons.door_sliding,
      'Eingang',
      searchTerms: ['entrance', 'door', 'eingangshalle', 'eingang'],
    ),
    IconOption(
      'pool',
      Icons.pool,
      'Poolhaus',
      searchTerms: ['pool house', 'pool', 'swimming', 'poolhaus', 'schwimmbad'],
    ),
    IconOption(
      'holiday_home',
      Icons.cottage,
      'Ferienhaus',
      searchTerms: [
        'holiday home',
        'cottage',
        'vacation',
        'ferienhaus',
        'ferienwohnung',
      ],
    ),
    IconOption(
      'hut',
      Icons.cabin,
      'Hütte',
      searchTerms: ['hut', 'cabin', 'hütte'],
    ),
    IconOption(
      'apartment',
      Icons.apartment,
      'Wohnung',
      searchTerms: ['apartment', 'flat', 'wohnung'],
    ),
    IconOption(
      'house',
      Icons.house,
      'Haus',
      searchTerms: ['house', 'home', 'zuhause', 'haus', 'eigenheim'],
    ),
    IconOption(
      'fireplace_room',
      Icons.fireplace,
      'Kaminzimmer',
      searchTerms: [
        'fireplace room',
        'fireplace',
        'kaminzimmer',
        'kamin',
        'feuer',
      ],
    ),
    IconOption(
      'pantry',
      Icons.inventory,
      'Vorratskammer',
      searchTerms: [
        'pantry',
        'storage',
        'inventory',
        'vorratskammer',
        'speisekammer',
      ],
    ),
    IconOption(
      'hobby_room',
      Icons.brush,
      'Hobbyraum',
      searchTerms: ['hobby room', 'hobby', 'brush', 'basteln', 'hobbyraum'],
    ),
    IconOption(
      'baby_room',
      Icons.baby_changing_station,
      'Babyzimmer',
      searchTerms: ['baby room', 'baby', 'changing station', 'babyzimmer'],
    ),
    IconOption(
      'bike_room',
      Icons.directions_bike,
      'Fahrradraum',
      searchTerms: ['bike room', 'bicycle', 'bike', 'fahrradraum', 'fahrrad'],
    ),
    IconOption(
      'wine_cellar',
      Icons.wine_bar,
      'Weinkeller',
      searchTerms: ['wine cellar', 'wine bar', 'wine', 'weinkeller', 'wein'],
    ),
    IconOption(
      'courtyard',
      Icons.park,
      'Innenhof',
      searchTerms: ['courtyard', 'park', 'inner courtyard', 'innenhof', 'hof'],
    ),
    IconOption(
      'parents_bedroom',
      Icons.king_bed,
      'Elternschlafzimmer',
      searchTerms: [
        'parents bedroom',
        'king bed',
        'bedroom',
        'elternschlafzimmer',
      ],
    ),
    IconOption(
      'winter_garden',
      Icons.sunny,
      'Wintergarten',
      searchTerms: [
        'winter garden',
        'conservatory',
        'sunny',
        'wintergarten',
        'sonne',
        'sun',
      ],
    ),
  ];

  static const List<IconOption> deviceIcons = <IconOption>[
    IconOption(
      'tv',
      Icons.tv,
      'Fernseher',
      searchTerms: ['tv', 'television', 'fernseher', 'fernsehgerät'],
    ),
    IconOption(
      'speaker',
      Icons.speaker,
      'Lautsprecher',
      searchTerms: [
        'speaker',
        'loudspeaker',
        'audio',
        'sound',
        'box',
        'lautsprecher',
      ],
    ),
    IconOption(
      'receiver',
      Icons.surround_sound,
      'Receiver',
      searchTerms: ['receiver', 'surround sound', 'av receiver', 'verstärker'],
    ),
    IconOption(
      'projector',
      Icons.videocam,
      'Projektor',
      searchTerms: [
        'projector',
        'beamer',
        'videocam',
        'video camera',
        'leinwand',
        'projektor',
      ],
    ),
    IconOption(
      'ac',
      Icons.ac_unit,
      'Klimagerät',
      searchTerms: [
        'air conditioning',
        'air conditioner',
        'ac unit',
        'klimagerät',
        'klima',
        'cooling',
      ],
    ),
    IconOption(
      'streaming',
      Icons.live_tv,
      'Streaming',
      searchTerms: ['streaming', 'live tv', 'stream'],
    ),
    IconOption(
      'fan',
      Icons.wind_power,
      'Ventilator',
      searchTerms: ['fan', 'ventilator', 'wind', 'wind power', 'lüfter'],
    ),
    IconOption(
      'light',
      Icons.lightbulb,
      'Licht',
      searchTerms: ['light', 'lamp', 'lightbulb', 'lampe', 'licht'],
    ),
    IconOption(
      'remote',
      Icons.settings_remote,
      'Fernbedienung',
      searchTerms: ['remote', 'remote control', 'fernbedienung'],
    ),
    IconOption(
      'soundbar',
      Icons.speaker_group,
      'Soundbar',
      searchTerms: ['soundbar', 'speaker group', 'sound bar', 'speaker'],
    ),
    IconOption(
      'cd_player',
      Icons.album,
      'CD-Player',
      searchTerms: ['cd player', 'cd', 'album', 'disc'],
    ),
    IconOption(
      'dvd_player',
      Icons.disc_full,
      'Blu-ray-/DVD-Player',
      searchTerms: [
        'dvd player',
        'blu-ray player',
        'bluray',
        'dvd',
        'disc',
        'blu ray',
      ],
    ),
    IconOption(
      'headphones',
      Icons.headphones,
      'Kopfhörer',
      searchTerms: ['headphones', 'earphones', 'audio', 'kopfhörer'],
    ),
    IconOption(
      'radio',
      Icons.radio,
      'Radio',
      searchTerms: ['radio', 'tuner', 'audio'],
    ),
    IconOption(
      'camera',
      Icons.photo_camera,
      'Kamera',
      searchTerms: ['camera', 'photo camera', 'webcam', 'kamera', 'foto'],
    ),
    IconOption(
      'console',
      Icons.videogame_asset,
      'Spielkonsole',
      searchTerms: [
        'console',
        'game console',
        'videogame',
        'gaming',
        'spielkonsole',
      ],
    ),
    IconOption(
      'monitor',
      Icons.monitor,
      'Monitor',
      searchTerms: ['monitor', 'screen', 'display', 'bildschirm'],
    ),
    IconOption(
      'computer',
      Icons.computer,
      'Computer',
      searchTerms: ['computer', 'pc', 'rechner'],
    ),
    IconOption(
      'printer',
      Icons.print,
      'Drucker',
      searchTerms: ['printer', 'print', 'drucker'],
    ),
    IconOption(
      'smart_hub',
      Icons.hub,
      'Smart-Home-Hub',
      searchTerms: ['smart hub', 'smart home hub', 'hub', 'home automation'],
    ),
    IconOption(
      'thermostat',
      Icons.thermostat,
      'Thermostat',
      searchTerms: [
        'thermostat',
        'heating control',
        'temperatur',
        'heizungsthermostat',
      ],
    ),
    IconOption(
      'heater',
      Icons.heat_pump,
      'Heizung',
      searchTerms: ['heater', 'heating', 'heat pump', 'heizung', 'warm'],
    ),
    IconOption(
      'air_purifier',
      Icons.air,
      'Luftreiniger',
      searchTerms: ['air purifier', 'air cleaner', 'purifier', 'luftreiniger'],
    ),
    IconOption(
      'humidifier',
      Icons.water_drop,
      'Luftbefeuchter',
      searchTerms: ['humidifier', 'water drop', 'befeuchter', 'luftbefeuchter'],
    ),
    IconOption(
      'vacuum',
      Icons.cleaning_services,
      'Staubsauger',
      searchTerms: [
        'vacuum',
        'vacuum cleaner',
        'cleaning',
        'staubsauger',
        'sauger',
      ],
    ),
    IconOption(
      'washing_machine',
      Icons.wash,
      'Waschmaschine',
      searchTerms: ['washing machine', 'washer', 'wash', 'waschmaschine'],
    ),
    IconOption(
      'dryer',
      Icons.dry,
      'Trockner',
      searchTerms: ['dryer', 'tumble dryer', 'dry', 'trockner'],
    ),
    IconOption(
      'stove',
      Icons.countertops,
      'Herd',
      searchTerms: ['stove', 'cooker', 'oven', 'herd', 'kochen'],
    ),
    IconOption(
      'microwave',
      Icons.microwave,
      'Mikrowelle',
      searchTerms: ['microwave', 'mikrowelle'],
    ),
    IconOption(
      'doorbell',
      Icons.doorbell,
      'Türklingel',
      searchTerms: ['doorbell', 'bell', 'klingel', 'türklingel'],
    ),
    IconOption(
      'smart_lock',
      Icons.fingerprint,
      'Türschloss',
      searchTerms: [
        'smart lock',
        'door lock',
        'fingerprint',
        'lock',
        'türschloss',
      ],
    ),
    IconOption(
      'blinds',
      Icons.blinds_closed,
      'Jalousie',
      searchTerms: ['blinds', 'blind', 'jalousie', 'rollo', 'shutter'],
    ),
    IconOption(
      'headset',
      Icons.headset,
      'Headset',
      searchTerms: ['headset', 'headphones', 'microphone', 'audio'],
    ),
    IconOption(
      'microphone',
      Icons.mic,
      'Mikrofon',
      searchTerms: ['microphone', 'mic', 'mikrofon'],
    ),
    IconOption(
      'smartphone',
      Icons.smartphone,
      'Handy',
      searchTerms: ['smartphone', 'phone', 'mobile', 'handy', 'mobiltelefon'],
    ),
    IconOption(
      'tablet',
      Icons.tablet,
      'Tablet',
      searchTerms: ['tablet', 'ipad'],
    ),
    IconOption(
      'smartwatch',
      Icons.watch,
      'Smartwatch',
      searchTerms: ['smartwatch', 'watch', 'uhr', 'smartwatch uhr'],
    ),
    IconOption(
      'charger',
      Icons.battery_charging_full,
      'Ladegerät',
      searchTerms: [
        'charger',
        'charging',
        'battery charging',
        'ladegerät',
        'akku',
      ],
    ),
    IconOption(
      'antenna',
      Icons.cell_tower,
      'Antenne',
      searchTerms: ['antenna', 'cell tower', 'antenne', 'empfang'],
    ),
    IconOption(
      'satellite_receiver',
      Icons.satellite_alt,
      'Sat-Empfänger',
      searchTerms: [
        'satellite receiver',
        'satellite',
        'sat',
        'receiver',
        'sat-empfänger',
        'empfänger',
      ],
    ),
    IconOption(
      'router',
      Icons.router,
      'Router',
      searchTerms: ['router', 'wifi router', 'wlan', 'netzwerk'],
    ),
    IconOption(
      'coffee_machine',
      Icons.coffee_maker,
      'Kaffeemaschine',
      searchTerms: [
        'coffee machine',
        'coffee maker',
        'coffee',
        'kaffeemaschine',
        'espresso',
      ],
    ),
  ];

  static const List<IconOption> keyIcons = <IconOption>[
    IconOption(
      'power',
      Icons.power_settings_new,
      'Ein/Aus',
      searchTerms: [
        'power',
        'power settings',
        'on',
        'off',
        'einschalten',
        'ausschalten',
        'ein',
        'aus',
      ],
    ),
    IconOption(
      'vol_up',
      Icons.volume_up,
      'Lauter',
      searchTerms: ['volume up', 'volume', 'vol', 'lauter', 'louder', 'loud'],
    ),
    IconOption(
      'vol_dn',
      Icons.volume_down,
      'Leiser',
      searchTerms: [
        'volume down',
        'volume',
        'vol',
        'leiser',
        'quieter',
        'soft',
      ],
    ),
    IconOption(
      'mute',
      Icons.volume_off,
      'Stumm',
      searchTerms: [
        'mute',
        'muted',
        'volume off',
        'silent',
        'stumm',
        'ton aus',
      ],
    ),
    IconOption(
      'ch_up',
      Icons.keyboard_double_arrow_up,
      'Sender +',
      searchTerms: ['channel up', 'channel', 'sender plus', 'kanal hoch'],
    ),
    IconOption(
      'ch_dn',
      Icons.keyboard_double_arrow_down,
      'Sender −',
      searchTerms: ['channel down', 'channel', 'sender minus', 'kanal runter'],
    ),
    IconOption(
      'up',
      Icons.keyboard_arrow_up,
      'Hoch',
      searchTerms: ['up', 'arrow up', 'hoch', 'nach oben'],
    ),
    IconOption(
      'down',
      Icons.keyboard_arrow_down,
      'Runter',
      searchTerms: ['down', 'arrow down', 'runter', 'nach unten'],
    ),
    IconOption(
      'left',
      Icons.keyboard_arrow_left,
      'Links',
      searchTerms: ['left', 'arrow left', 'links'],
    ),
    IconOption(
      'right',
      Icons.keyboard_arrow_right,
      'Rechts',
      searchTerms: ['right', 'arrow right', 'rechts'],
    ),
    IconOption(
      'ok',
      Icons.check_circle_outline,
      'OK',
      searchTerms: ['ok', 'confirm', 'check', 'bestätigen', 'haken'],
    ),
    IconOption(
      'home',
      Icons.home,
      'Start',
      searchTerms: ['home', 'start', 'house', 'haus', 'startseite'],
    ),
    IconOption(
      'back',
      Icons.arrow_back,
      'Zurück',
      searchTerms: ['back', 'arrow back', 'return', 'zurück'],
    ),
    IconOption(
      'menu',
      Icons.menu,
      'Menü',
      searchTerms: ['menu', 'navigation', 'menü', 'liste'],
    ),
    IconOption(
      'exit',
      Icons.logout,
      'Beenden',
      searchTerms: ['exit', 'logout', 'quit', 'beenden', 'verlassen'],
    ),
    IconOption(
      'info',
      Icons.info_outline,
      'Info',
      searchTerms: ['info', 'information', 'details', 'informationen'],
    ),
    IconOption(
      'input',
      Icons.input,
      'Quelle',
      searchTerms: ['input', 'source', 'quelle', 'eingang', 'anschluss'],
    ),
    IconOption(
      'settings',
      Icons.settings,
      'Einstellungen',
      searchTerms: [
        'settings',
        'setting',
        'einstellungen',
        'tune',
        'konfigurieren',
      ],
    ),
    IconOption(
      'play',
      Icons.play_arrow,
      'Wiedergabe',
      searchTerms: ['play', 'playback', 'wiedergabe', 'abspielen'],
    ),
    IconOption(
      'pause',
      Icons.pause,
      'Pause',
      searchTerms: ['pause', 'pausieren', 'unterbrechen'],
    ),
    IconOption(
      'stop',
      Icons.stop,
      'Stopp',
      searchTerms: ['stop', 'stopp', 'anhalten'],
    ),
    IconOption(
      'rewind',
      Icons.fast_rewind,
      'Zurückspulen',
      searchTerms: ['rewind', 'fast rewind', 'backwards', 'zurückspulen'],
    ),
    IconOption(
      'forward',
      Icons.fast_forward,
      'Vorspulen',
      searchTerms: ['forward', 'fast forward', 'vorspulen'],
    ),
    IconOption(
      'record',
      Icons.fiber_manual_record,
      'Aufnahme',
      searchTerms: ['record', 'recording', 'aufnahme', 'aufnehmen'],
    ),
    IconOption(
      'guide',
      Icons.event_note,
      'Programmführer',
      searchTerms: [
        'guide',
        'programme guide',
        'program guide',
        'epg',
        'programmführer',
      ],
    ),
    IconOption(
      'text',
      Icons.text_fields,
      'Teletext',
      searchTerms: ['text', 'teletext', 'text fields', 'videotext'],
    ),
    IconOption(
      'subtitle',
      Icons.closed_caption,
      'Untertitel',
      searchTerms: [
        'subtitle',
        'subtitles',
        'closed caption',
        'caption',
        'untertitel',
      ],
    ),
    IconOption(
      'key',
      Icons.touch_app,
      'Taste',
      searchTerms: ['key', 'button', 'taste', 'touch', 'knopf'],
    ),
    // Ziffern: Tasten funktionieren auch ohne Symbol nur mit der Beschriftung.
    IconOption(
      'num_1',
      Icons.looks_one,
      'Ziffer 1',
      searchTerms: ['number 1', 'digit 1', 'one', 'ziffer eins', '1'],
    ),
    IconOption(
      'num_2',
      Icons.looks_two,
      'Ziffer 2',
      searchTerms: ['number 2', 'digit 2', 'two', 'ziffer zwei', '2'],
    ),
    IconOption(
      'num_3',
      Icons.looks_3,
      'Ziffer 3',
      searchTerms: ['number 3', 'digit 3', 'three', 'ziffer drei', '3'],
    ),
    IconOption(
      'num_4',
      Icons.looks_4,
      'Ziffer 4',
      searchTerms: ['number 4', 'digit 4', 'four', 'ziffer vier', '4'],
    ),
    IconOption(
      'num_5',
      Icons.looks_5,
      'Ziffer 5',
      searchTerms: ['number 5', 'digit 5', 'five', 'ziffer fünf', '5'],
    ),
    IconOption(
      'num_6',
      Icons.looks_6,
      'Ziffer 6',
      searchTerms: ['number 6', 'digit 6', 'six', 'ziffer sechs', '6'],
    ),
    IconOption(
      'num_7',
      Icons.filter_7,
      'Ziffer 7',
      searchTerms: ['number 7', 'digit 7', 'seven', 'ziffer sieben', '7'],
    ),
    IconOption(
      'num_8',
      Icons.filter_8,
      'Ziffer 8',
      searchTerms: ['number 8', 'digit 8', 'eight', 'ziffer acht', '8'],
    ),
    IconOption(
      'num_9',
      Icons.filter_9,
      'Ziffer 9',
      searchTerms: ['number 9', 'digit 9', 'nine', 'ziffer neun', '9'],
    ),
    IconOption(
      'numpad',
      Icons.numbers,
      'Ziffernblock',
      searchTerms: [
        'numpad',
        'number pad',
        'numbers',
        'ziffernblock',
        'tastatur',
      ],
    ),
    IconOption(
      'voice_control',
      Icons.mic_none,
      'Sprachsteuerung',
      searchTerms: [
        'voice control',
        'voice',
        'speech',
        'sprachsteuerung',
        'stimme',
      ],
    ),
    IconOption(
      'mic_off',
      Icons.mic_off,
      'Mikrofon aus',
      searchTerms: [
        'mic off',
        'microphone off',
        'mute mic',
        'mikrofon aus',
        'stummschalten',
      ],
    ),
    IconOption(
      'audiotrack',
      Icons.audiotrack,
      'Audiospur',
      searchTerms: [
        'audiotrack',
        'audio track',
        'audio',
        'soundtrack',
        'audiospur',
      ],
    ),
    IconOption(
      'language',
      Icons.language,
      'Sprache',
      searchTerms: ['language', 'sprache', 'audio language', 'landessprache'],
    ),
    IconOption(
      'zoom_in',
      Icons.zoom_in,
      'Vergrößern',
      searchTerms: ['zoom in', 'zoom', 'enlarge', 'vergrößern'],
    ),
    IconOption(
      'zoom_out',
      Icons.zoom_out,
      'Verkleinern',
      searchTerms: ['zoom out', 'zoom', 'shrink', 'verkleinern'],
    ),
    IconOption(
      'page_up',
      Icons.expand_less,
      'Seite hoch',
      searchTerms: ['page up', 'page', 'expand less', 'seite hoch'],
    ),
    IconOption(
      'page_down',
      Icons.expand_more,
      'Seite runter',
      searchTerms: ['page down', 'page', 'expand more', 'seite runter'],
    ),
    IconOption(
      'skip_next',
      Icons.skip_next,
      'Nächster Titel',
      searchTerms: [
        'skip next',
        'next track',
        'next song',
        'nächster titel',
        'weiter',
      ],
    ),
    IconOption(
      'skip_prev',
      Icons.skip_previous,
      'Vorheriger Titel',
      searchTerms: [
        'skip previous',
        'previous track',
        'previous',
        'vorheriger titel',
        'zurück',
      ],
    ),
    IconOption(
      'next',
      Icons.arrow_forward,
      'Weiter',
      searchTerms: ['next', 'arrow forward', 'forward', 'weiter'],
    ),
    IconOption(
      'search',
      Icons.search,
      'Suchen',
      searchTerms: ['search', 'suchen', 'find', 'lookup'],
    ),
    IconOption(
      'adjust',
      Icons.tune,
      'Anpassen',
      searchTerms: [
        'adjust',
        'tune',
        'anpassen',
        'einstellen',
        'feinabstimmung',
      ],
    ),
    IconOption(
      'epg',
      Icons.list,
      'Senderliste',
      searchTerms: [
        'epg',
        'programme guide',
        'channel list',
        'senderliste',
        'guide',
      ],
    ),
    IconOption(
      'article',
      Icons.article,
      'Textanzeige',
      searchTerms: ['article', 'text display', 'textanzeige', 'artikel'],
    ),
    IconOption(
      'favorite',
      Icons.favorite,
      'Favorit',
      searchTerms: [
        'favorite',
        'favourite',
        'heart',
        'star',
        'favorit',
        'liebling',
      ],
    ),
    IconOption(
      'bookmark',
      Icons.bookmark,
      'Merkliste',
      searchTerms: ['bookmark', 'saved', 'lesezeichen', 'merkliste'],
    ),
    IconOption(
      'timer',
      Icons.timer,
      'Timer',
      searchTerms: ['timer', 'zeitmesser', 'uhr', 'schedule'],
    ),
    IconOption(
      'clock',
      Icons.access_time,
      'Uhrzeit',
      searchTerms: ['clock', 'time', 'uhrzeit', 'uhr', 'access time'],
    ),
    IconOption(
      'brightness_up',
      Icons.brightness_high,
      'Heller',
      searchTerms: [
        'brightness up',
        'brightness high',
        'brighter',
        'more light',
        'heller',
      ],
    ),
    IconOption(
      'brightness_down',
      Icons.brightness_low,
      'Dunkler',
      searchTerms: [
        'brightness down',
        'brightness low',
        'dimmer',
        'less light',
        'dunkler',
      ],
    ),
    IconOption(
      'contrast',
      Icons.contrast,
      'Kontrast',
      searchTerms: ['contrast', 'kontrast'],
    ),
    IconOption(
      'dark_mode',
      Icons.dark_mode,
      'Nachtmodus',
      searchTerms: [
        'dark mode',
        'night mode',
        'nachtmodus',
        'dunkel',
        'nightmode',
      ],
    ),
    IconOption(
      'light_mode',
      Icons.light_mode,
      'Tagmodus',
      searchTerms: ['light mode', 'day mode', 'tagmodus', 'hell'],
    ),
    IconOption(
      'fullscreen',
      Icons.fullscreen,
      'Vollbild',
      searchTerms: ['fullscreen', 'full screen', 'vollbild'],
    ),
    IconOption(
      'screenshot',
      Icons.screenshot,
      'Bildschirmfoto',
      searchTerms: ['screenshot', 'screen capture', 'bildschirmfoto', 'foto'],
    ),
    // Farbkreise: gleiches Symbol, die Bezeichnung unterscheidet die Taste.
    IconOption(
      'red',
      Icons.circle,
      'Rot',
      searchTerms: ['red', 'rot', 'circle', 'kreis'],
    ),
    IconOption(
      'green',
      Icons.circle,
      'Grün',
      searchTerms: ['green', 'grün', 'circle', 'kreis'],
    ),
    IconOption(
      'yellow',
      Icons.circle,
      'Gelb',
      searchTerms: ['yellow', 'gelb', 'circle', 'kreis'],
    ),
    IconOption(
      'blue',
      Icons.circle,
      'Blau',
      searchTerms: ['blue', 'blau', 'circle', 'kreis'],
    ),
    IconOption(
      'help',
      Icons.help,
      'Hilfe',
      searchTerms: ['help', 'hilfe', 'support', 'fragezeichen'],
    ),
    IconOption(
      'bluetooth',
      Icons.bluetooth,
      'Bluetooth',
      searchTerms: ['bluetooth', 'funk', 'drahtlos'],
    ),
    IconOption(
      'wifi',
      Icons.wifi,
      'WLAN',
      searchTerms: ['wifi', 'wlan', 'wireless', 'funknetzwerk'],
    ),
    IconOption(
      'battery',
      Icons.battery_full,
      'Akku',
      searchTerms: ['battery', 'akku', 'battery full', 'akkustand'],
    ),
    IconOption(
      'lock_closed',
      Icons.lock_outline,
      'Sperren',
      searchTerms: ['lock', 'locked', 'sperren', 'sichern', 'schließen'],
    ),
    IconOption(
      'lock_open',
      Icons.lock_open,
      'Entsperren',
      searchTerms: ['unlock', 'lock open', 'entsperren', 'öffnen'],
    ),
    IconOption(
      'repeat',
      Icons.repeat,
      'Wiederholen',
      searchTerms: ['repeat', 'wiederholen', 'loop', 'wiederholung'],
    ),
    IconOption(
      'more',
      Icons.more_horiz,
      'Weitere Optionen',
      searchTerms: ['more', 'more options', 'additional', 'weitere optionen'],
    ),
    IconOption(
      'subtitle_off',
      Icons.closed_caption_off,
      'Untertitel aus',
      searchTerms: [
        'subtitle off',
        'subtitles off',
        'closed caption off',
        'untertitel aus',
      ],
    ),
    IconOption(
      'play_pause',
      Icons.play_circle_outline,
      'Wiedergabe/Pause',
      searchTerms: [
        'play pause',
        'play',
        'pause',
        'toggle play',
        'wiedergabe und pause',
      ],
    ),
    IconOption(
      'quiet',
      Icons.volume_mute,
      'Leise',
      searchTerms: ['quiet', 'volume mute', 'leise', 'silent', 'low volume'],
    ),
    // Beleuchtung: Farbtemperatur, Warm-/Kaltweiß und Schlaflicht.
    // Eigene Glyphen wie auf einer Lampen-Fernbedienung: Sonne mit +/−
    // für die Helligkeit und K+/K−-Pillen für die Farbtemperatur. Als
    // `IconData` steht hier nur ein Platzhalter, die eigentliche
    // Darstellung zeichnet `customIconWidget` als Widget.
    IconOption(
      'sun_plus',
      Icons.wb_sunny,
      'Sonne + (Helligkeit)',
      searchTerms: [
        'sun plus',
        'brightness plus',
        'sonne plus',
        'helligkeit plus',
        'plus',
      ],
    ),
    IconOption(
      'sun_minus',
      Icons.wb_sunny,
      'Sonne − (Helligkeit)',
      searchTerms: [
        'sun minus',
        'brightness minus',
        'sonne minus',
        'helligkeit minus',
        'minus',
      ],
    ),
    IconOption(
      'kelvin_plus',
      Icons.wb_sunny,
      'Farbtemperatur K+',
      searchTerms: [
        'k+',
        'kelvin plus',
        'color temperature up',
        'farbtemperatur plus',
      ],
    ),
    IconOption(
      'kelvin_minus',
      Icons.ac_unit_outlined,
      'Farbtemperatur K−',
      searchTerms: [
        'k-',
        'kelvin minus',
        'color temperature down',
        'farbtemperatur minus',
      ],
    ),
    IconOption(
      'color_temp_warmer',
      Icons.wb_sunny,
      'Farbtemperatur wärmer (K+)',
      searchTerms: [
        'color temperature warmer',
        'colour temperature warmer',
        'color temp warmer',
        'warmer',
        'warm',
        'kelvin plus',
        'farbtemperatur wärmer',
      ],
    ),
    IconOption(
      'color_temp_colder',
      Icons.ac_unit_outlined,
      'Farbtemperatur kälter (K−)',
      searchTerms: [
        'color temperature colder',
        'colour temperature colder',
        'color temp colder',
        'colder',
        'cold',
        'kelvin minus',
        'farbtemperatur kälter',
      ],
    ),
    IconOption(
      'warmer',
      Icons.device_thermostat_outlined,
      'Wärmer',
      searchTerms: [
        'warmer',
        'warm',
        'thermostat',
        'higher temperature',
        'wärmer',
      ],
    ),
    IconOption(
      'cooler',
      Icons.snowing,
      'Kälter',
      searchTerms: [
        'cooler',
        'cold',
        'colder',
        'snowing',
        'lower temperature',
        'kälter',
      ],
    ),
    IconOption(
      'warm_white',
      Icons.wb_incandescent_outlined,
      'Warmweiß',
      searchTerms: ['warm white', 'incandescent', 'warmweiß', 'lampe'],
    ),
    IconOption(
      'cold_white',
      Icons.sunny_snowing,
      'Kaltweiß',
      searchTerms: ['cold white', 'kaltweiß', 'cold light', 'tageslicht'],
    ),
    IconOption(
      'night_light',
      Icons.nightlight_round_outlined,
      'Nachtlicht',
      searchTerms: ['night light', 'nightlight', 'nachtlicht', 'schlaflicht'],
    ),
    IconOption(
      'sleep_light',
      Icons.bedtime_outlined,
      'Schlaflicht',
      searchTerms: [
        'sleep light',
        'bedtime',
        'sleep',
        'schlaflicht',
        'schlafen',
      ],
    ),
    IconOption(
      'flashlight',
      Icons.flashlight_on_outlined,
      'Taschenlampe',
      searchTerms: ['flashlight', 'torch', 'taschenlampe', 'lampe'],
    ),
    IconOption(
      'bulb',
      Icons.lightbulb_outline,
      'Glühbirne',
      searchTerms: ['bulb', 'lightbulb', 'lamp', 'glühbirne', 'birne'],
    ),
    // Eigene Glyphen (wie Timer-Badges): Lichterkette mit
    // durchhängendem Kabel und LED-Strip als Wellenlinie mit
    // Leuchtdioden – als IconData nur Platzhalter.
    IconOption(
      'string_lights',
      Icons.lightbulb_outline,
      'Lichterkette',
      searchTerms: [
        'string lights',
        'fairy lights',
        'christmas lights',
        'lichterkette',
        'weihnachtsbaum',
        'weihnachten',
        'girlande',
      ],
    ),
    IconOption(
      'led_strip',
      Icons.linear_scale,
      'LED-Strip',
      searchTerms: [
        'led strip',
        'led band',
        'strip light',
        'led streifen',
        'streifenlicht',
        'rgb strip',
      ],
    ),
    // Weitere Beleuchtungs-Symbole in der Formensprache der
    // Material Design Icons (wie in Home Assistant genutzt),
    // als gebündelte SVG-Assets (siehe `_assetIconPaths`).
    IconOption(
      'led_strip_variant',
      Icons.linear_scale,
      'LED-Strip Variante',
      searchTerms: ['led strip variant', 'led streifen variante'],
    ),
    IconOption(
      'pine_tree',
      Icons.lightbulb_outline,
      'Tanne',
      searchTerms: ['pine tree', 'christmas tree', 'tanne', 'weihnachtsbaum'],
    ),
    IconOption(
      'floor_lamp',
      Icons.lightbulb_outline,
      'Stehleuchte',
      searchTerms: ['floor lamp', 'stehleuchte', 'standlampe'],
    ),
    IconOption(
      'desk_lamp',
      Icons.lightbulb_outline,
      'Schreibtischlampe',
      searchTerms: ['desk lamp', 'schreibtischlampe'],
    ),
    IconOption(
      'ceiling_light',
      Icons.lightbulb_outline,
      'Deckenleuchte',
      searchTerms: ['ceiling light', 'deckenleuchte', 'deckenlampe'],
    ),
    IconOption(
      'ceiling_light_multiple',
      Icons.lightbulb_outline,
      'Deckenleuchten',
      searchTerms: ['ceiling lights', 'deckenleuchten'],
    ),
    IconOption(
      'table_lamp',
      Icons.lightbulb_outline,
      'Tischlampe',
      searchTerms: ['table lamp', 'tischlampe'],
    ),
    IconOption(
      'lightbulb_on',
      Icons.lightbulb_outline,
      'Glühbirne an',
      searchTerms: ['lightbulb on', 'glühbirne an', 'lampe an'],
    ),
    IconOption(
      'lightbulb_off',
      Icons.lightbulb_outline,
      'Glühbirne aus',
      searchTerms: ['lightbulb off', 'glühbirne aus', 'lampe aus'],
    ),
    IconOption(
      'lightbulb_night',
      Icons.lightbulb_outline,
      'Glühbirne Nacht',
      searchTerms: ['lightbulb night', 'nachtlicht birne'],
    ),
    IconOption(
      'lightbulb_group',
      Icons.lightbulb_outline,
      'Glühbirnengruppe',
      searchTerms: ['lightbulb group', 'glühbirnengruppe', 'lampen gruppe'],
    ),
    IconOption(
      'led_on',
      Icons.lightbulb_outline,
      'LED an',
      searchTerms: ['led on', 'led an'],
    ),
    IconOption(
      'led_off',
      Icons.lightbulb_outline,
      'LED aus',
      searchTerms: ['led off', 'led aus'],
    ),
    IconOption(
      'led_outline',
      Icons.lightbulb_outline,
      'LED Umriss',
      searchTerms: ['led outline', 'led umriss'],
    ),
    IconOption(
      'led_variant_on',
      Icons.lightbulb_outline,
      'LED-Variante an',
      searchTerms: ['led variant on', 'led variante an'],
    ),
    IconOption(
      'led_variant_off',
      Icons.lightbulb_outline,
      'LED-Variante aus',
      searchTerms: ['led variant off', 'led variante aus'],
    ),
    IconOption(
      'spotlight',
      Icons.lightbulb_outline,
      'Spotlicht',
      searchTerms: ['spotlight', 'spotlicht', 'strahler'],
    ),
    IconOption(
      'wall_sconce',
      Icons.lightbulb_outline,
      'Wandleuchte',
      searchTerms: ['wall sconce', 'wandleuchte', 'wandlampe'],
    ),
    IconOption(
      'track_light',
      Icons.lightbulb_outline,
      'Schienenleuchte',
      searchTerms: ['track light', 'schienenleuchte', 'schienenstrahler'],
    ),
    IconOption(
      'color_tone',
      Icons.color_lens_outlined,
      'Farbton',
      searchTerms: [
        'color tone',
        'colour tone',
        'color lens',
        'colour',
        'farbton',
        'farbe',
      ],
    ),
    IconOption(
      'color_gradient',
      Icons.gradient_outlined,
      'Farbverlauf',
      searchTerms: [
        'color gradient',
        'colour gradient',
        'gradient',
        'farbverlauf',
        'verlauf',
      ],
    ),
    // Schlaf-Timer-Badges wie auf echten Fernbedienungen: runder
    // Uhr-Ring mit Strichen und Kurzlabel in der Mitte (eigene
    // Glyphe, siehe `customIconWidget`).
    IconOption(
      'timer_15m',
      Icons.timer_outlined,
      'Timer 15 Min.',
      searchTerms: [
        'timer 15',
        '15m',
        '15 min',
        'sleep timer',
        'schlaf timer',
        'timer',
        'zeit',
      ],
    ),
    IconOption(
      'timer_30m',
      Icons.timer_outlined,
      'Timer 30 Min.',
      searchTerms: [
        'timer 30',
        '30m',
        '30 min',
        'sleep timer',
        'schlaf timer',
        'timer',
        'zeit',
      ],
    ),
    IconOption(
      'timer_60m',
      Icons.timer_outlined,
      'Timer 60 Min.',
      searchTerms: [
        'timer 60',
        '60m',
        '60 min',
        '1h',
        'sleep timer',
        'schlaf timer',
        'timer',
        'zeit',
      ],
    ),
    IconOption(
      'timer_90m',
      Icons.timer_outlined,
      'Timer 90 Min.',
      searchTerms: [
        'timer 90',
        '90m',
        '90 min',
        'sleep timer',
        'schlaf timer',
        'timer',
        'zeit',
      ],
    ),
    IconOption(
      'timer_2h',
      Icons.timer_outlined,
      'Timer 2 Std.',
      searchTerms: [
        'timer 2h',
        '2h',
        '2 stunden',
        'sleep timer',
        'schlaf timer',
        'timer',
        'zeit',
      ],
    ),
    IconOption(
      'timer_4h',
      Icons.timer_outlined,
      'Timer 4 Std.',
      searchTerms: [
        'timer 4h',
        '4h',
        '4 stunden',
        'sleep timer',
        'schlaf timer',
        'timer',
        'zeit',
      ],
    ),
    IconOption(
      'timer_6h',
      Icons.timer_outlined,
      'Timer 6 Std.',
      searchTerms: [
        'timer 6h',
        '6h',
        '6 stunden',
        'sleep timer',
        'schlaf timer',
        'timer',
        'zeit',
      ],
    ),
    IconOption(
      'timer_8h',
      Icons.timer_outlined,
      'Timer 8 Std.',
      searchTerms: [
        'timer 8h',
        '8h',
        '8 stunden',
        'sleep timer',
        'schlaf timer',
        'timer',
        'zeit',
      ],
    ),
  ];

  static const List<IconOption> macroIcons = <IconOption>[
    IconOption(
      'movie',
      Icons.movie,
      'Filmabend',
      searchTerms: [
        'movie',
        'film',
        'movie night',
        'filmabend',
        'cinema',
        'video',
      ],
    ),
    IconOption(
      'night',
      Icons.nightlight,
      'Gute Nacht',
      searchTerms: [
        'night',
        'good night',
        'nightlight',
        'sleep',
        'schlafen',
        'gute nacht',
      ],
    ),
    IconOption(
      'music',
      Icons.music_note,
      'Musik',
      searchTerms: ['music', 'musik', 'music note', 'audio', 'song', 'lied'],
    ),
    IconOption(
      'game',
      Icons.sports_esports,
      'Spielen',
      searchTerms: ['game', 'gaming', 'play', 'spielen', 'esports', 'sport'],
    ),
    IconOption(
      'coffee',
      Icons.coffee,
      'Morgen',
      searchTerms: ['coffee', 'kaffee', 'morning coffee', 'breakfast coffee'],
    ),
    IconOption(
      'bedtime',
      Icons.bedtime,
      'Schlafen',
      searchTerms: ['bedtime', 'sleep', 'schlafen', 'going to bed', 'night'],
    ),
    IconOption(
      'celebration',
      Icons.celebration,
      'Party',
      searchTerms: ['celebration', 'party', 'feier', 'celebrate'],
    ),
    IconOption(
      'bolt',
      Icons.bolt,
      'Schnellstart',
      searchTerms: [
        'bolt',
        'quick start',
        'fast start',
        'schnellstart',
        'blitz',
        'schnell',
      ],
    ),
    IconOption(
      'star',
      Icons.star,
      'Favorit',
      searchTerms: ['star', 'favorite', 'stern', 'favorit', 'preferred'],
    ),
    IconOption(
      'energy',
      Icons.eco,
      'Energie sparen',
      searchTerms: [
        'energy',
        'eco',
        'energy saving',
        'energie sparen',
        'umwelt',
        'sparen',
      ],
    ),
    IconOption(
      'heart',
      Icons.favorite_border,
      'Herz',
      searchTerms: ['heart', 'favorite', 'herz', 'love', 'liebe'],
    ),
    IconOption(
      'reading',
      Icons.menu_book,
      'Lesen',
      searchTerms: ['reading', 'read', 'book', 'lesen', 'buch'],
    ),
    IconOption(
      'work',
      Icons.work,
      'Arbeiten',
      searchTerms: ['work', 'working', 'arbeiten', 'office', 'job', 'arbeit'],
    ),
    IconOption(
      'relax',
      Icons.spa,
      'Entspannen',
      searchTerms: [
        'relax',
        'relaxing',
        'spa',
        'entspannen',
        'wellness',
        'ruhe',
      ],
    ),
    IconOption(
      'travel',
      Icons.flight,
      'Reisen',
      searchTerms: ['travel', 'flight', 'reisen', 'journey', 'reise', 'urlaub'],
    ),
    IconOption(
      'car',
      Icons.directions_car,
      'Auto',
      searchTerms: ['car', 'driving', 'auto', 'directions car', 'fahren'],
    ),
    IconOption(
      'meditation',
      Icons.self_improvement,
      'Meditation',
      searchTerms: [
        'meditation',
        'self improvement',
        'yoga',
        'achtsamkeit',
        'entspannen',
      ],
    ),
    IconOption(
      'alarm_clock',
      Icons.alarm,
      'Wecker',
      searchTerms: [
        'alarm clock',
        'alarm',
        'wecker',
        'morning alarm',
        'aufwachen',
      ],
    ),
    IconOption(
      'rocket',
      Icons.rocket_launch,
      'Rakete',
      searchTerms: ['rocket', 'rocket launch', 'rakete', 'start'],
    ),
    IconOption(
      'podcast',
      Icons.podcasts,
      'Podcast',
      searchTerms: ['podcast', 'podcasts', 'audio show'],
    ),
    IconOption(
      'photo',
      Icons.image,
      'Foto',
      searchTerms: ['photo', 'image', 'foto', 'picture', 'bild'],
    ),
    IconOption(
      'cooking',
      Icons.restaurant,
      'Kochen',
      searchTerms: ['cooking', 'restaurant', 'cook', 'kochen', 'essen', 'food'],
    ),
    IconOption(
      'shower',
      Icons.shower,
      'Duschen',
      searchTerms: ['shower', 'duschen', 'baden', 'bath'],
    ),
    IconOption(
      'sport',
      Icons.sports,
      'Sport',
      searchTerms: ['sports', 'exercise', 'training', 'sport treiben'],
    ),
    IconOption(
      'weather',
      Icons.cloud,
      'Wetter',
      searchTerms: ['weather', 'cloud', 'wetter', 'cloudy', 'sunny'],
    ),
    IconOption(
      'focus',
      Icons.gps_fixed,
      'Fokus',
      searchTerms: [
        'focus',
        'focused',
        'concentration',
        'fokus',
        'konzentration',
        'ziel',
      ],
    ),
    IconOption(
      'shopping',
      Icons.shopping_cart,
      'Einkaufen',
      searchTerms: ['shopping', 'shopping cart', 'buy', 'einkaufen'],
    ),
    IconOption(
      'learn',
      Icons.school,
      'Lernen',
      searchTerms: ['learn', 'learning', 'school', 'lernen', 'schule', 'study'],
    ),
    IconOption(
      'pets',
      Icons.pets,
      'Haustiere',
      searchTerms: ['pets', 'pet', 'haustiere', 'animals', 'tiere'],
    ),
    IconOption(
      'health',
      Icons.healing,
      'Gesundheit',
      searchTerms: ['health', 'healing', 'gesundheit', 'wellbeing', 'medical'],
    ),
    IconOption(
      'sunrise',
      Icons.wb_sunny,
      'Aufwachen',
      searchTerms: [
        'sunrise',
        'wake up',
        'aufwachen',
        'morning',
        'sonnenaufgang',
        'sunny',
      ],
    ),
    IconOption(
      'laptop',
      Icons.laptop,
      'Computerarbeit',
      searchTerms: [
        'laptop',
        'computer work',
        'notebook',
        'computerarbeit',
        'arbeit',
      ],
    ),
    IconOption(
      'friends',
      Icons.people,
      'Freunde',
      searchTerms: ['friends', 'people', 'freunde', 'social', 'familie'],
    ),
    IconOption(
      'ambience',
      Icons.auto_awesome,
      'Lichtstimmung',
      searchTerms: [
        'ambience',
        'atmosphere',
        'light mood',
        'lichtstimmung',
        'stimmung',
      ],
    ),
    IconOption(
      'call',
      Icons.call,
      'Telefonieren',
      searchTerms: [
        'call',
        'calling',
        'telefonieren',
        'phone',
        'anruf',
        'telefon',
      ],
    ),
    IconOption(
      'welcome_home',
      Icons.home_work,
      'Zuhause',
      searchTerms: [
        'welcome home',
        'home',
        'zuhause',
        'coming home',
        'home work',
      ],
    ),
  ];

  /// ID der Kategorie „Alle Symbole“ (kein Filter, immer sichtbar).
  static const String allCategoryId = 'alle';

  /// Kategorien der Fullscreen-Symbolauswahl in Anzeige-Reihenfolge.
  ///
  /// Die Zugehörigkeit eines Symbols wird in [iconInCategory] geprüft:
  /// explizite Schlüssel ([_categoryExplicitKeys]) oder Wortstamm-Treffer
  /// in Schlüssel, Bezeichnung oder Suchbegriffen ([_categoryStems]).
  /// Mehrfachzugehörigkeit ist erlaubt (z. B. `wb_sunny` in Beleuchtung
  /// und Natur & Wetter). Die Ersteintrag (`alle`) bleibt immer sichtbar;
  /// alle anderen Reiter blendet die Auswahlseite aus, wenn die
  /// aktuellen Optionen darin keine Treffer haben.
  static const List<IconCategory> iconCategories = <IconCategory>[
    IconCategory(id: allCategoryId, label: 'Alle Symbole', icon: Icons.apps),
    IconCategory(
      id: 'beleuchtung',
      label: 'Beleuchtung',
      icon: Icons.lightbulb,
    ),
    IconCategory(id: 'tv_media', label: 'TV & Media', icon: Icons.tv),
    IconCategory(id: 'haus', label: 'Haus & Räume', icon: Icons.house),
    IconCategory(
      id: 'natur_wetter',
      label: 'Natur & Wetter',
      icon: Icons.wb_cloudy,
    ),
    IconCategory(id: 'zeit', label: 'Zeit & Datum', icon: Icons.schedule),
    IconCategory(id: 'essen', label: 'Essen & Trinken', icon: Icons.restaurant),
    IconCategory(id: 'verkehr', label: 'Verkehr', icon: Icons.directions_car),
    IconCategory(id: 'personen', label: 'Personen', icon: Icons.people),
    IconCategory(id: 'ui', label: 'UI & Symbole', icon: Icons.tune),
    IconCategory(id: 'zahlen', label: 'Zahlen', icon: Icons.numbers),
  ];

  /// Explizite Symbolschlüssel je Kategorie (neben den Wortstämmen in
  /// [_categoryStems]). Schlüssel, die in einer konkreten Optionsliste
  /// gar nicht vorkommen, matchen einfach nie.
  static final Map<String, Set<String>> _categoryExplicitKeys =
      <String, Set<String>>{
        'beleuchtung': <String>{
          'sun_plus',
          'sun_minus',
          'kelvin_plus',
          'kelvin_minus',
          'color_temp_warmer',
          'color_temp_colder',
          'warmer',
          'cooler',
          'warm_white',
          'cold_white',
          'night_light',
          'sleep_light',
          'flashlight',
          'bulb',
          'string_lights',
          'led_strip',
          'led_strip_variant',
          'pine_tree',
          'floor_lamp',
          'desk_lamp',
          'ceiling_light',
          'ceiling_light_multiple',
          'table_lamp',
          'lightbulb_on',
          'lightbulb_off',
          'lightbulb_night',
          'lightbulb_group',
          'led_on',
          'led_off',
          'led_outline',
          'led_variant_on',
          'led_variant_off',
          'spotlight',
          'wall_sconce',
          'track_light',
          'brightness_up',
          'brightness_down',
          'light',
          'dark_mode',
          'light_mode',
          'sunrise',
          'ambience',
        },
        'tv_media': <String>{
          'vol_up',
          'vol_dn',
          'mute',
          'quiet',
          'ch_up',
          'ch_dn',
          'play',
          'pause',
          'play_pause',
          'stop',
          'rewind',
          'forward',
          'record',
          'guide',
          'subtitle',
          'subtitle_off',
          'audiotrack',
          'skip_next',
          'skip_prev',
          'epg',
          'text',
          'tv',
          'speaker',
          'soundbar',
          'cd_player',
          'dvd_player',
          'headphones',
          'headset',
          'radio',
          'camera',
          'projector',
          'streaming',
          'console',
          'monitor',
          'movie',
          'podcast',
          'photo',
          'music',
          'game',
          'microphone',
          'mic_off',
          'voice_control',
          'receiver',
          'satellite_receiver',
        },
        // Alle Raum-Symbole gehören zur Haus-Kategorie.
        'haus': <String>{for (final option in roomIcons) option.key},
        'zeit': <String>{
          'timer',
          'clock',
          'alarm_clock',
          'timer_15m',
          'timer_30m',
          'timer_60m',
          'timer_90m',
          'timer_2h',
          'timer_4h',
          'timer_6h',
          'timer_8h',
        },
        'zahlen': <String>{
          'num_1',
          'num_2',
          'num_3',
          'num_4',
          'num_5',
          'num_6',
          'num_7',
          'num_8',
          'num_9',
          'numpad',
        },
      };

  /// Wortstämme je Kategorie: Ein Symbol gehört zur Kategorie, wenn ein
  /// Stamm in seinem normalisierten Schlüssel, seiner Bezeichnung oder
  /// einem seiner Suchbegriffe vorkommt (Leerzeichen-Varianten werden
  /// zusätzlich als Schlüsselform mit `_` geprüft). Die Stämme sind
  /// gegen die Schlüssel der Gesamtliste geprüft; Stämme ohne echte
  /// Treffer (`furniture`, `flower`, `flame`, `flake`) sind weggelassen.
  static const Map<String, List<String>> _categoryStems =
      <String, List<String>>{
        'beleuchtung': <String>[
          'light',
          'lamp',
          'bulb',
          'bright',
          'sun',
          'moon',
          'flashlight',
          'night',
          'bedtime',
          'wb_',
          'incandescent',
        ],
        'tv_media': <String>[
          'tv',
          'movie',
          'video',
          'play',
          'pause',
          'volume',
          'speaker',
          'music',
          'audio',
          'radio',
          'camera',
          'photo',
          'image',
          'mic',
          'headphone',
          'podcast',
          'album',
          'disc',
          'broadcast',
          'caption',
          'record',
        ],
        'haus': <String>[
          'home',
          'house',
          'room',
          'kitchen',
          'bed',
          'bath',
          'sofa',
          'door',
          'garden',
          'yard',
          'warehouse',
          'garage',
          'balcony',
          'deck',
          'roof',
          'stairs',
        ],
        'natur_wetter': <String>[
          'sun',
          'cloud',
          'rain',
          'snow',
          'storm',
          'thunder',
          'tree',
          'leaf',
          'water',
          'fire',
          'park',
          'nature',
          'weather',
          'umbrella',
          'wb_',
        ],
        'zeit': <String>[
          'clock',
          'timer',
          'schedule',
          'calendar',
          'alarm',
          'watch',
          'date',
          'hourglass',
          'history',
          'event',
        ],
        'essen': <String>[
          'food',
          'restaurant',
          'coffee',
          'pizza',
          'cake',
          'dining',
          'lunch',
          'dinner',
          'fastfood',
          'bakery',
          'icecream',
          'egg',
          'kitchen',
          'local_dining',
          'local_cafe',
          'local_pizza',
          'soup_kitchen',
        ],
        'verkehr': <String>[
          'car',
          'bike',
          'bicycle',
          'flight',
          'plane',
          'train',
          'ship',
          'boat',
          'bus',
          'taxi',
          'directions_',
          'commute',
          'ev_',
          'scooter',
          'tram',
          'subway',
          'sailing',
        ],
        'personen': <String>[
          'person',
          'people',
          'group',
          'man',
          'woman',
          'child',
          'family',
          'social',
          'face',
          'account',
          'accessibility',
          'emoji_people',
        ],
        'ui': <String>[
          'arrow',
          'check',
          'close',
          'add',
          'remove',
          'plus',
          'minus',
          'star',
          'heart',
          'favorite',
          'search',
          'settings',
          'tune',
          'menu',
          'more',
          'info',
          'warning',
          'error',
          'lock',
          'edit',
          'delete',
          'upload',
          'download',
          'share',
          'sort',
          'filter',
          'home',
        ],
        'zahlen': <String>['looks_', 'filter_', 'numbers'],
      };

  /// Normalisiert einen Text für den Kategorie-Abgleich: Kleinbuchstaben
  /// und Umlaute wie in der Symbol-Suche gefaltet (ä→a, ö→o, ü→u, ß→ss,
  /// ae/oe/ue auf dieselbe Basis), damit z. B. deutsche Bezeichnungen
  /// und Suchbegriffe mit den (englischen) Stämmen vergleichbar sind.
  static String _normalizeCategoryText(String value) {
    return value
        .toLowerCase()
        .replaceAll('ä', 'a')
        .replaceAll('ö', 'o')
        .replaceAll('ü', 'u')
        .replaceAll('ß', 'ss')
        .replaceAll('ae', 'a')
        .replaceAll('oe', 'o')
        .replaceAll('ue', 'u');
  }

  /// Ob [option] zur Kategorie [category] gehört.
  ///
  /// Die Kategorie „Alle Symbole“ ([allCategoryId]) enthält jedes Symbol.
  /// Sonst gilt: expliziter Schlüssel in [_categoryExplicitKeys] oder ein
  /// Wortstamm aus [_categoryStems] in Schlüssel, Bezeichnung oder
  /// Suchbegriffen (normalisiert, siehe [_normalizeCategoryText]).
  /// Unbekannte Kategorie-IDs enthalten kein Symbol. Mehrfachzugehörigkeit
  /// über mehrere Kategorien ist möglich und gewollt.
  static bool iconInCategory(IconOption option, IconCategory category) {
    if (category.id == allCategoryId) return true;
    final explicitKeys = _categoryExplicitKeys[category.id];
    if (explicitKeys != null && explicitKeys.contains(option.key)) {
      return true;
    }
    final stems = _categoryStems[category.id];
    if (stems == null || stems.isEmpty) return false;
    final texts = <String>[
      _normalizeCategoryText(option.key),
      _normalizeCategoryText(option.label),
      for (final term in option.searchTerms) _normalizeCategoryText(term),
    ];
    // Bezeichnungen mit Leerzeichen („Power Settings“) sollen auch in
    // Schlüsselform („power_settings“) über `_`-Stämme findbar sein.
    final haystacks = <String>[
      ...texts,
      for (final text in texts) text.replaceAll(' ', '_'),
    ];
    for (final stem in stems) {
      for (final haystack in haystacks) {
        if (haystack.contains(stem)) return true;
      }
    }
    return false;
  }

  /// Die Optionen, die zur Kategorie mit [categoryId] gehören.
  ///
  /// Für [allCategoryId] (und defensiv für unbekannte IDs) wird die
  /// Liste unverändert zurückgegeben. Die Reihenfolge bleibt erhalten.
  static List<IconOption> optionsInCategory(
    List<IconOption> options,
    String categoryId,
  ) {
    if (categoryId == allCategoryId) return options;
    for (final category in iconCategories) {
      if (category.id == categoryId) {
        return options
            .where((option) => iconInCategory(option, category))
            .toList();
      }
    }
    return options;
  }

  /// Die Kategorien, die für [options] als Reiter angezeigt werden:
  /// „Alle Symbole“ immer, jede andere Kategorie nur mit mindestens
  /// einem Treffer in [options] (Reihenfolge wie [iconCategories]).
  static List<IconCategory> categoriesForOptions(List<IconOption> options) {
    return <IconCategory>[
      for (final category in iconCategories)
        if (category.id == allCategoryId ||
            options.any((option) => iconInCategory(option, category)))
          category,
    ];
  }

  /// Alle auswählbaren Symbole: zuerst die kuratierten Listen oben
  /// ([roomIcons], [deviceIcons], [keyIcons], [macroIcons]), danach die
  /// vollständige Material-Liste ([kAllMaterialIcons] aus
  /// `all_material_icons.dart`).
  ///
  /// Dedupliziert nach Schlüssel mit Vorrang für die kuratierten Einträge:
  /// Ein Schlüssel, der in einer kuratierten Liste (oder bereits in einer
  /// früheren kuratierten Liste) vorkommt, wird aus der Gesamtliste nicht
  /// noch einmal aufgenommen. So bleiben bestehende Schlüssel, Symbole und
  /// Bezeichnungen unverändert gültig und die Gesamtliste ist rein additiv.
  static final List<IconOption> _allIcons = _buildAllIcons();

  /// Die Gesamtliste aller Symbole (kuratiert + alle Material-Symbole),
  /// dedupliziert nach Schlüssel; kuratierte Einträge haben Vorrang.
  static List<IconOption> get allIcons => _allIcons;

  static List<IconOption> _buildAllIcons() {
    final seenKeys = <String>{};
    final result = <IconOption>[];
    void addAll(Iterable<IconOption> options) {
      for (final option in options) {
        if (seenKeys.add(option.key)) result.add(option);
      }
    }

    addAll(roomIcons);
    addAll(deviceIcons);
    addAll(keyIcons);
    addAll(macroIcons);
    addAll(kAllMaterialIcons);
    return List<IconOption>.unmodifiable(result);
  }

  /// Nachschlagetabelle für [iconFor]: die Gesamtliste ([allIcons]),
  /// darübergelegt die historischen [_icons] (gewinnen bei gleichen
  /// Schlüsseln, damit gespeicherte Schlüssel ihr bisheriges Symbol
  /// behalten). Enthält dadurch auch Schlüssel, die nur in [_icons]
  /// vorkommen (z. B. 'living_room').
  static final Map<String, IconData> _allIconsByKey = <String, IconData>{
    for (final option in _allIcons) option.key: option.icon,
    ..._icons,
  };

  /// Liefert das Symbol zu einem Schlüssel oder [fallback].
  ///
  /// Findet neben den kuratierten Schlüsseln auch jeden Schlüssel der
  /// Gesamtliste ([allIcons] / [kAllMaterialIcons]).
  static IconData? iconFor(String? key, {IconData? fallback}) {
    if (key == null) return fallback;
    return _allIconsByKey[key] ?? fallback;
  }

  /// Lesbare Bezeichnung zu einem Schlüssel aus der Gesamtliste
  /// (kuratierte Einträge haben Vorrang); `null`, wenn unbekannt.
  static String? labelForKey(String? key) {
    if (key == null) return null;
    for (final option in _allIcons) {
      if (option.key == key) return option.label;
    }
    return null;
  }

  /// Symbol für eine Gerätekategorie (Fallback: Fernbedienung).
  static IconData deviceIcon(String? key) =>
      iconFor(key, fallback: Icons.settings_remote)!;

  /// Symbol für einen Raum (Fallback: Raum-Symbol).
  static IconData roomIcon(String? key) =>
      iconFor(key, fallback: Icons.meeting_room)!;

  /// Symbol für ein Makro (Fallback: Filmklappe).
  static IconData macroIcon(String? key) =>
      iconFor(key, fallback: Icons.movie)!;

  /// Symbol für eine Taste; `null`, wenn bewusst kein Symbol gewählt wurde.
  static IconData? keyIcon(String? key) => iconFor(key);

  /// Kurzlabel der Timer-Badges (Schlaf-Timer-Symbole wie auf
  /// echten Fernbedienungen, z. B. „2H“ im Uhr-Ring): Schlüssel →
  /// im Badge angezeigtes Kurzlabel. Minuten-Badges zeigen nur
  /// die Zahl, Stunden-Badges Zahl + `H` (wie aufgedruckt).
  static const Map<String, String> timerBadgeLabels = <String, String>{
    'timer_15m': '15',
    'timer_30m': '30',
    'timer_60m': '60',
    'timer_90m': '90',
    'timer_2h': '2H',
    'timer_4h': '4H',
    'timer_6h': '6H',
    'timer_8h': '8H',
  };

  /// Gebündelte SVG-Symbole in der Formensprache der Material
  /// Design Icons (wie sie Home Assistant nutzt), z. B. der
  /// LED-Strip. Schlüssel → Asset-Pfad unter `assets/mdi_icons/`.
  static const Map<String, String> _assetIconPaths = <String, String>{
    'led_strip': 'assets/mdi_icons/led-strip.svg',
    'led_strip_variant': 'assets/mdi_icons/led-strip-variant.svg',
    'string_lights': 'assets/mdi_icons/string-lights.svg',
    'pine_tree': 'assets/mdi_icons/pine-tree.svg',
    'floor_lamp': 'assets/mdi_icons/floor-lamp.svg',
    'desk_lamp': 'assets/mdi_icons/desk-lamp.svg',
    'ceiling_light': 'assets/mdi_icons/ceiling-light.svg',
    'ceiling_light_multiple':
        'assets/mdi_icons/ceiling-light-multiple.svg',
    'table_lamp': 'assets/mdi_icons/lamp.svg',
    'lightbulb_on': 'assets/mdi_icons/lightbulb-on.svg',
    'lightbulb_off': 'assets/mdi_icons/lightbulb-off.svg',
    'lightbulb_night': 'assets/mdi_icons/lightbulb-night.svg',
    'lightbulb_group': 'assets/mdi_icons/lightbulb-group.svg',
    'led_on': 'assets/mdi_icons/led-on.svg',
    'led_off': 'assets/mdi_icons/led-off.svg',
    'led_outline': 'assets/mdi_icons/led-outline.svg',
    'led_variant_on': 'assets/mdi_icons/led-variant-on.svg',
    'led_variant_off': 'assets/mdi_icons/led-variant-off.svg',
    'spotlight': 'assets/mdi_icons/spotlight.svg',
    'wall_sconce': 'assets/mdi_icons/wall-sconce.svg',
    'track_light': 'assets/mdi_icons/track-light.svg',
  };

  /// Ob [key] eine eigene, als Widget gezeichnete Glyphe oder ein
  /// gebündeltes SVG-Symbol ist (`sun_plus`, `sun_minus`,
  /// `kelvin_plus`, `kelvin_minus`, [_assetIconPaths],
  /// Timer-Badges aus [timerBadgeLabels]) – Symbole wie Sonne
  /// mit +/−, die K+/K−-Pille, Lichterkette, LED-Strip oder
  /// Timer-Badges gibt es nicht als Material-Icons. Alle anderen
  /// Schlüssel nutzen ein `IconData` aus [iconFor].
  static bool isCustomDrawnIcon(String key) =>
      key == 'sun_plus' ||
      key == 'sun_minus' ||
      key == 'kelvin_plus' ||
      key == 'kelvin_minus' ||
      _assetIconPaths.containsKey(key) ||
      timerBadgeLabels.containsKey(key);

  /// Zeichnet die eigene Glyphe zu [key] als Widget in der Größe [size]
  /// und Farbe [color]; `null`, wenn [key] keine eigene Glyphe ist
  /// (dann greift der normale `Icon`-Pfad über [iconFor]).
  static Widget? customIconWidget(
    String key, {
    required double size,
    required Color color,
  }) {
    final assetPath = _assetIconPaths[key];
    if (assetPath != null) {
      return SvgPicture.asset(
        assetPath,
        width: size,
        height: size,
        fit: BoxFit.contain,
        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      );
    }
    switch (key) {
      case 'sun_plus':
        return _SunBrightnessGlyph(size: size, color: color, plus: true);
      case 'sun_minus':
        return _SunBrightnessGlyph(size: size, color: color, plus: false);
      case 'kelvin_plus':
        return _KelvinPillGlyph(size: size, color: color, label: 'K+');
      case 'kelvin_minus':
        return _KelvinPillGlyph(size: size, color: color, label: 'K−');

      default:
        final badgeLabel = timerBadgeLabels[key];
        if (badgeLabel != null) {
          return _TimerBadgeGlyph(size: size, color: color, label: badgeLabel);
        }
        return null;
    }
  }

  /// Das darstellbare Symbol zu [key]: die eigene Glyphe aus
  /// [customIconWidget], falls vorhanden, sonst ein `Icon` mit dem
  /// `IconData` aus [iconFor] (Platzhalter eingeschlossen).
  static Widget iconWidget(
    String key, {
    required double size,
    required Color color,
  }) {
    return customIconWidget(key, size: size, color: color) ??
        Icon(iconFor(key), size: size, color: color);
  }
}

/// Eigene Glyphe „Sonne mit +“ bzw. „Sonne mit −“ für die Helligkeit
/// (wie auf einer Lampen-Fernbedienung): zentrierte Sonne bei etwa
/// 72 % der Größe und ein Plus-/Minuszeichen bei etwa 42 % rechts
/// unten in der Ecke außerhalb der Sonnenscheibe. Rein über Widgets
/// gezeichnet, monochrom in [color].
class _SunBrightnessGlyph extends StatelessWidget {
  final double size;
  final Color color;

  /// `true` = Pluszeichen ([Icons.add]), `false` = Minus ([Icons.remove]).
  final bool plus;

  const _SunBrightnessGlyph({
    required this.size,
    required this.color,
    required this.plus,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: <Widget>[
          Align(
            alignment: Alignment.center,
            child: Icon(Icons.wb_sunny, size: size * 0.72, color: color),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Icon(
              plus ? Icons.add : Icons.remove,
              size: size * 0.42,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Eigene Glyphe „K+“ bzw. „K−“ für die Farbtemperatur: Pille mit
/// Rahmen (Borderstärke etwa 9 % der Größe) und zentriertem Text
/// (Schrift etwa 44 % der Größe, fett). Die Pille bleibt innerhalb
/// der vorgegebenen [size] × [size]-Fläche – notfalls schrumpft der
/// Text über eine `FittedBox`, statt überzulaufen.
class _KelvinPillGlyph extends StatelessWidget {
  final double size;
  final Color color;

  /// Angezeigter Text: `K+` oder `K−`.
  final String label;

  const _KelvinPillGlyph({
    required this.size,
    required this.color,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Center(
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: size * 0.18,
            vertical: size * 0.06,
          ),
          decoration: BoxDecoration(
            border: Border.all(color: color, width: size * 0.09),
            borderRadius: BorderRadius.circular(size * 0.5),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: size * 0.44,
                fontWeight: FontWeight.w700,
                height: 1,
                color: color,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Eigene Glyphe „Timer-Badge“ (Schlaf-Timer wie auf echten
/// Fernbedienungen, z. B. „2H“): Uhr-Ring mit Strichmarkierungen
/// und Kurzlabel in der Mitte, monochrom in [color]. Der Ring
/// bleibt innerhalb der vorgegebenen [size] × [size]-Fläche.
class _TimerBadgeGlyph extends StatelessWidget {
  final double size;
  final Color color;

  /// Angezeigtes Kurzlabel, z. B. `30` oder `2H`.
  final String label;

  const _TimerBadgeGlyph({
    required this.size,
    required this.color,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _TimerBadgePainter(color: color, label: label),
      ),
    );
  }
}

/// Malt das Timer-Badge: dicker Außenring, zwölf kurze Striche
/// an der Innenseite des Rings (wie Stundenmarken) und das
/// Kurzlabel zentriert.
class _TimerBadgePainter extends CustomPainter {
  final Color color;
  final String label;

  const _TimerBadgePainter({required this.color, required this.label});

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide / 2;
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = radius * 0.24
      ..color = color;
    canvas.drawCircle(center, radius - ringPaint.strokeWidth / 2, ringPaint);

    final tickPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = radius * 0.09
      ..strokeCap = StrokeCap.round
      ..color = color;
    final innerR = radius * 0.72;
    final outerR = radius * 0.86;
    for (var i = 0; i < 12; i++) {
      final angle = i * (3.141592653589793 / 6);
      final dx = math.cos(angle);
      final dy = math.sin(angle);
      canvas.drawLine(
        center + Offset(dx * innerR, dy * innerR),
        center + Offset(dx * outerR, dy * outerR),
        tickPaint,
      );
    }

    final textPainter = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          fontSize: radius * (label.length > 2 ? 0.62 : 0.78),
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    textPainter.paint(
      canvas,
      center - Offset(textPainter.width / 2, textPainter.height / 2),
    );
  }

  @override
  bool shouldRepaint(_TimerBadgePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.label != label;
}

