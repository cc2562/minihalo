/// Runs before Halo's Console bundle so the page starts in the same appearance
/// as the Flutter shell and never flashes a light editor in dark mode.
String buildEditorThemeBootstrapScript({required bool dark}) {
  final theme = dark ? 'dark' : 'light';
  final buffer = StringBuffer(
    'if (document.documentElement) { '
    'document.documentElement.setAttribute("data-theme", "$theme"); '
    'document.documentElement.style.colorScheme = "$theme"; '
    'document.documentElement.classList.add("minihalo-stripped");',
  );
  if (dark) {
    buffer.write(
      'document.documentElement.classList.add("dark", "minihalo-dark");',
    );
  }
  buffer.write('}');
  return buffer.toString();
}
