/// Which server an API request targets.
enum ApiBackend {
  app('app', '普通'),
  admin('admin', '后台');

  const ApiBackend(this.id, this.label);

  final String id;
  final String label;

  static ApiBackend parse(Object? value) {
    return '$value' == admin.id ? admin : app;
  }
}
