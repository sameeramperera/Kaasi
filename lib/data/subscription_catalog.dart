import 'package:flutter/foundation.dart' show immutable;

import 'dart:ui' show Color;

/// A well-known service, offered when adding a subscription.
@immutable
class SubService {
  const SubService(this.id, this.name, this.group, this.rgb, {this.symbol});
  final String id;
  final String name;
  final String group;
  final int rgb;

  /// A Material symbol when no logo is bundled.
  final String? symbol;

  Color get color => Color(0xFF000000 | rgb);

  /// The logo, or null to draw [symbol].
  String? get logo => symbol == null ? 'assets/icons/brands/$id.svg' : null;

  /// Dark glyphs on very light colours.
  bool get lightBg => color.computeLuminance() > 0.6;
}

const subGroups = ['Video', 'Music & books', 'AI', 'Cloud & apps', 'Games', 'Health & learning', 'Social & reading'];

const subCatalog = [
  SubService('netflix', 'Netflix', 'Video', 0xE50914),
  SubService('youtube', 'YouTube Premium', 'Video', 0xFF0000),
  SubService('disneyplus', 'Disney+', 'Video', 0x113CCF, symbol: 'movie'),
  SubService('primevideo', 'Prime Video', 'Video', 0x00A8E1, symbol: 'smart_display'),
  SubService('hbomax', 'HBO Max', 'Video', 0x002BE7),
  SubService('appletv', 'Apple TV+', 'Video', 0x000000),
  SubService('paramountplus', 'Paramount+', 'Video', 0x0064FF),
  SubService('crunchyroll', 'Crunchyroll', 'Video', 0xFF5E00),
  SubService('dazn', 'DAZN', 'Video', 0x0C161C),
  SubService('twitch', 'Twitch', 'Video', 0x9146FF),
  SubService('spotify', 'Spotify', 'Music & books', 0x1DB954),
  SubService('applemusic', 'Apple Music', 'Music & books', 0xFA243C),
  SubService('youtubemusic', 'YouTube Music', 'Music & books', 0xFF0000),
  SubService('tidal', 'TIDAL', 'Music & books', 0x000000),
  SubService('deezer', 'Deezer', 'Music & books', 0xA238FF),
  SubService('soundcloud', 'SoundCloud', 'Music & books', 0xFF5500),
  SubService('audible', 'Audible', 'Music & books', 0xF8991C),
  SubService('kindle', 'Kindle Unlimited', 'Music & books', 0x146EB4, symbol: 'auto_stories'),
  SubService('chatgpt', 'ChatGPT', 'AI', 0x10A37F, symbol: 'smart_toy'),
  SubService('claude', 'Claude', 'AI', 0xD97757),
  SubService('googlegemini', 'Google Gemini', 'AI', 0x8E75B2),
  SubService('perplexity', 'Perplexity', 'AI', 0x1FB8CD),
  SubService('icloud', 'iCloud+', 'Cloud & apps', 0x3693F3),
  SubService('googleone', 'Google One', 'Cloud & apps', 0x4285F4, symbol: 'cloud'),
  SubService('microsoft365', 'Microsoft 365', 'Cloud & apps', 0xD83B01, symbol: 'description'),
  SubService('dropbox', 'Dropbox', 'Cloud & apps', 0x0061FF),
  SubService('adobe', 'Adobe Creative Cloud', 'Cloud & apps', 0xDA1F26, symbol: 'brush'),
  SubService('canva', 'Canva', 'Cloud & apps', 0x00C4CC, symbol: 'palette'),
  SubService('notion', 'Notion', 'Cloud & apps', 0x000000),
  SubService('figma', 'Figma', 'Cloud & apps', 0xF24E1E),
  SubService('evernote', 'Evernote', 'Cloud & apps', 0x00A82D),
  SubService('todoist', 'Todoist', 'Cloud & apps', 0xE44332),
  SubService('grammarly', 'Grammarly', 'Cloud & apps', 0x027E6F),
  SubService('zoom', 'Zoom', 'Cloud & apps', 0x0B5CFF),
  SubService('1password', '1Password', 'Cloud & apps', 0x145FE4),
  SubService('bitwarden', 'Bitwarden', 'Cloud & apps', 0x175DDC),
  SubService('proton', 'Proton', 'Cloud & apps', 0x6D4AFF),
  SubService('tuta', 'Tuta', 'Cloud & apps', 0x850122, symbol: 'mail'),
  SubService('nordvpn', 'NordVPN', 'Cloud & apps', 0x4687FF),
  SubService('expressvpn', 'ExpressVPN', 'Cloud & apps', 0xDA3940),
  SubService('playstation', 'PlayStation Plus', 'Games', 0x0070D1),
  SubService('xbox', 'Xbox Game Pass', 'Games', 0x107C10, symbol: 'sports_esports'),
  SubService('nintendo', 'Nintendo Switch Online', 'Games', 0xE60012, symbol: 'videogame_asset'),
  SubService('applearcade', 'Apple Arcade', 'Games', 0x000000),
  SubService('duolingo', 'Duolingo', 'Health & learning', 0x58CC02),
  SubService('headspace', 'Headspace', 'Health & learning', 0xF47D31),
  SubService('strava', 'Strava', 'Health & learning', 0xFC4C02),
  SubService('peloton', 'Peloton', 'Health & learning', 0x181A1D),
  SubService('amazonprime', 'Amazon Prime', 'Social & reading', 0x00A8E1, symbol: 'local_shipping'),
  SubService('linkedin', 'LinkedIn Premium', 'Social & reading', 0x0A66C2, symbol: 'work'),
  SubService('x', 'X Premium', 'Social & reading', 0x000000),
  SubService('discord', 'Discord Nitro', 'Social & reading', 0x5865F2),
  SubService('telegram', 'Telegram Premium', 'Social & reading', 0x26A5E4),
  SubService('patreon', 'Patreon', 'Social & reading', 0x000000),
  SubService('medium', 'Medium', 'Social & reading', 0x000000),
  SubService('substack', 'Substack', 'Social & reading', 0xFF6719),
  SubService('tinder', 'Tinder', 'Social & reading', 0xFF6B6B),
];

SubService? subService(String? id) => id == null ? null : subCatalog.where((s) => s.id == id).firstOrNull;
