/// Only share a public detail link. Drop tracking parameters and fragments.
Uri? gifLink(Uri page) {
  if (page.scheme != 'https' ||
      !{'giphy.com', 'www.giphy.com'}.contains(page.host) ||
      page.userInfo.isNotEmpty ||
      page.port != 443) {
    return null;
  }
  final parts = page.pathSegments;
  if (parts.length != 2 ||
      parts.first != 'gifs' ||
      !RegExp(r'^(?:[a-zA-Z0-9]+-)*[a-zA-Z0-9]{5,64}$').hasMatch(parts.last)) {
    return null;
  }
  return Uri.https('giphy.com', page.path);
}
