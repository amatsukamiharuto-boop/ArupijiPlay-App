/// Pengaturan layanan AI untuk fitur terjemahan. Sengaja tidak tampil di layar Pengaturan.
///
/// Nilainya dibaca saat build. build.yml mengambilnya dari GitHub Secrets AI_API_KEY, AI_BASE_URL,
/// dan AI_MODEL lewat --dart-define, jadi API key tidak perlu ditulis di repo.
///
/// Repo ini publik. Jangan menulis API key langsung di file ini: key di repo publik cepat bocor dan
/// biasanya langsung dicabut oleh penyedianya. Walau lewat Secrets, key tetap ikut terkemas di dalam APK
/// dan bisa diambil orang yang membongkar APK-nya. Untuk pemakaian umum, pakai key dengan batas kuota rendah.
class TranslateConfig {
  static const apiKey = String.fromEnvironment('AI_API_KEY', defaultValue: '');
  static const baseUrl = String.fromEnvironment('AI_BASE_URL', defaultValue: 'https://api.openai.com/v1');
  static const model = String.fromEnvironment('AI_MODEL', defaultValue: 'gpt-4o-mini');

  /// false kalau key belum diisi. Fitur terjemahan menampilkan pesan, bukan error.
  static bool get ready => apiKey.trim().isNotEmpty && baseUrl.trim().isNotEmpty && model.trim().isNotEmpty;
}
