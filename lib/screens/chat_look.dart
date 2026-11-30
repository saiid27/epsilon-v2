part of '../main.dart';

/// One look of the group chat: its colours and its font.
class ChatLook {
  const ChatLook({
    required this.id,
    required this.title,
    required this.font,
    required this.wall,
    required this.bar,
    required this.incoming,
    required this.outgoing,
    required this.text,
    required this.muted,
    required this.accent,
  });

  final String id;
  final String title;
  final String font;
  final Color wall;
  final Color bar;
  final Color incoming;
  final Color outgoing;
  final Color text;
  final Color muted;
  final Color accent;

  /// The text style every label in the chat inherits.
  TextStyle get textStyle => GoogleFonts.getFont(font, color: text);

  /// A: dark and elegant, Tajawal for easy reading on dark screens.
  /// Blue of the logo: the default look.
  /// Blue of the logo on a dark wallpaper: the default look.
  static const blue = ChatLook(
    id: 'blue',
    title: 'أزرق (ألوان الشعار)',
    font: 'Cairo',
    wall: Color(0xFF0E1621),
    bar: Color(0xFF2F5BD3),
    incoming: Color(0xFF182533),
    outgoing: Color(0xFF2B5278),
    text: Color(0xFFF2F5F8),
    muted: Color(0xFF8D9AAE),
    accent: Color(0xFF2F8FE8),
  );

  /// Yellow of the logo.
  static const yellow = ChatLook(
    id: 'yellow',
    title: 'أصفر (ألوان الشعار)',
    font: 'Cairo',
    wall: Color(0xFFFFF7D9),
    bar: Color(0xFFB96D00),
    incoming: Color(0xFFFFFFFF),
    outgoing: Color(0xFFFFEFB0),
    text: Color(0xFF3A2A00),
    muted: Color(0xFF7A6A3A),
    accent: Color(0xFFF1B91C),
  );

  static const all = [blue, yellow];

  static ChatLook byId(String? id) =>
      all.firstWhere((l) => l.id == id, orElse: () => blue);
}

/// The look the chat uses now. Changed from the chat's settings sheet.
final ValueNotifier<ChatLook> chatLook = ValueNotifier<ChatLook>(ChatLook.blue);

/// Reads the chosen look from the phone (once, when the app starts a chat).
Future<void> loadChatLook() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    chatLook.value = ChatLook.byId(prefs.getString('chat_look'));
  } on Object {
    // Keep the default look.
  }
}

Future<void> saveChatLook(ChatLook look) async {
  chatLook.value = look;
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('chat_look', look.id);
  } on Object {
    // The choice still applies for this session.
  }
}
