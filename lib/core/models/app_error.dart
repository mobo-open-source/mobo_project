/// A user-facing error described by a short [title] and a longer [subtitle].
class AppError {
  final String title;
  final String subtitle;

  AppError({required this.title, required this.subtitle});
}