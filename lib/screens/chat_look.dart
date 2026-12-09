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

  /// Light blue look from the design: deep blue header, light wall,
  /// white and pale-blue bubbles, solid blue buttons.
  static const blue = ChatLook(
    id: 'blue',
    title: 'أزرق (ألوان التصميم)',
    font: 'Cairo',
    // Epsilon palette: main background, primary blue header, white and light
    // blue bubbles, navy text, secondary grey-blue text, action blue accent.
    wall: Color(0xFFF5F7FB),
    bar: Color(0xFF1769FF),
    incoming: Color(0xFFFFFFFF),
    outgoing: Color(0xFFE8F1FF),
    text: Color(0xFF172B4D),
    muted: Color(0xFF8794A8),
    accent: Color(0xFF1769FF),
  );

  // One color for every chat.
  static const all = [blue];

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
