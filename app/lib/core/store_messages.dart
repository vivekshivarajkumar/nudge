part of 'store.dart';

/// Corrections stay with the original, including their delivery state. Removing
/// or expiring it cannot leave a second copy of the text in a control queue.
extension MessageActions on Store {
  bool _available(Chat c, Message m) =>
      chatById(c.id) == c &&
      c.open &&
      !c.sealed &&
      c.message(m.id) == m &&
      (m.ends == null || m.ends! > _ageing.now);

  bool canEdit(Chat c, Message m) {
    final age = DateTime.now().difference(m.at);
    return m.mine &&
        m.kind == MsgKind.text &&
        !m.blurred &&
        (m.sent || c.isDemo) &&
        !age.isNegative &&
        age < Message.editWindow &&
        m.edits.length < Message.maxEdits &&
        _available(c, m);
  }

  Future<bool> editText(Chat c, Message m, String replacement) async {
    final text = replacement.trim();
    if (!canEdit(c, m) || text.isEmpty || text == m.body || !_fitsEdit(text)) {
      return false;
    }
    final edit = MessageEdit(
      m.edits.length + 1,
      DateTime.now().difference(m.at).inMilliseconds,
      text,
      {
        if (c.direct) c.id,
        if (c.group case final g?)
          for (final member in g.others)
            if (m.audience.contains(member.id)) member.id,
      },
    );
    m.addEdit(edit);
    await _commit();
    if (_available(c, m)) _sendEdit(c, m, edit);
    return true;
  }

  // Leave space for escaping and the control fields in a padded envelope.
  bool _fitsEdit(String text) =>
      fitsPacket(text) && utf8.encode(jsonEncode(text)).length <= 36000;

  void _sendEdit(Chat c, Message m, MessageEdit edit, {String? only}) {
    for (final peer in edit.pending.toList()) {
      if (only != null && only != peer) continue;
      if (c.group case final g?) {
        if (g.members[peer]?.isIn != true || !m.audience.contains(peer)) {
          continue;
        }
      } else if (!c.direct || peer != c.id) {
        continue;
      }
      _editNote(
        c,
        peer,
        NoteKind.edit,
        '${m.id}|${edit.version}|${edit.elapsed}|${edit.text}',
      );
    }
  }

  void _editNote(Chat c, String peer, NoteKind kind, String body) {
    final id = newId();
    if (c.group case final g?) {
      transport?.sendRaw(
        g.me,
        peer,
        id,
        () => GroupStore._wordsOf(id, {'o': kind.name, 'b': body}),
      );
    } else if (c.direct && c.id == peer) {
      transport?.sendNote(peer, Note(kind, id, body));
    }
  }

  Future<void> _receiveEdit(
    Chat c,
    String from,
    NoteKind kind,
    String body,
  ) async {
    final parts = body.split('|');
    if (parts.length < 2) return;
    final m = c.message(parts.first);
    final version = int.tryParse(parts[1]);
    if (m == null ||
        m.kind != MsgKind.text ||
        m.doubt != null ||
        version == null ||
        version < 1 ||
        version > Message.maxEdits ||
        !c.open ||
        c.sealed ||
        (m.ends != null && m.ends! <= _ageing.now)) {
      return;
    }
    final old = m.edits.where((e) => e.version == version).firstOrNull;
    if (kind == NoteKind.edited) {
      if (m.mine &&
          parts.length == 2 &&
          old != null &&
          old.pending.remove(from)) {
        m.saved = false;
        await _commit(notify: false);
      }
      return;
    }
    if (m.mine ||
        parts.length < 4 ||
        (c.direct
            ? from != c.id
            : c.group == null || m.from != from || !wroteIt(from, m.id))) {
      return;
    }
    final elapsed = int.tryParse(parts[2]);
    final text = parts.skip(3).join('|');
    if (elapsed == null ||
        elapsed < 0 ||
        elapsed >= Message.editWindow.inMilliseconds ||
        text.trim().isEmpty ||
        !_fitsEdit(text)) {
      return;
    }
    if (old == null) {
      m.addEdit(MessageEdit(version, elapsed, text));
      await _commit();
    } else if (old.text != text || old.elapsed != elapsed) {
      return;
    }
    _editNote(c, from, NoteKind.edited, '${m.id}|$version');
  }

  bool attachmentAvailable(Chat c, Message m) =>
      !_over && !_emptying && _available(c, m) && m.kind == MsgKind.document;

  /// Reserve the opening only after successful verification and decoding.
  /// The viewer waits for the write before exposing any pixels.
  Future<bool> openMedia(Chat c, Message m, Uint8List bytes) async {
    final doc = m.document;
    if (doc == null ||
        doc.views == 0 ||
        m.mine ||
        m.exhausted ||
        !attachmentAvailable(c, m) ||
        !doc.matches(bytes)) {
      return false;
    }
    m.countOpening();
    try {
      await _commit();
    } catch (_) {
      // The write may have partially succeeded. Keep the reservation in
      // memory and fail closed, without displaying the image.
      return false;
    }
    if (m.exhausted && !_filesInUse.contains(m.id)) await files?.remove(m.id);
    return attachmentAvailable(c, m);
  }

  bool canForward(Chat c, Message m) =>
      (m.document?.views ?? 0) == 0 &&
      !m.blurred &&
      m.doubt == null &&
      _available(c, m) &&
      switch (m.kind) {
        MsgKind.text ||
        MsgKind.sticker ||
        MsgKind.named ||
        MsgKind.words ||
        MsgKind.added ||
        MsgKind.voice ||
        MsgKind.document => true,
        _ => false,
      };

  /// Forward one fresh copy. No original author, quote, reactions, group ID,
  /// history or file address crosses the conversation boundary.
  Future<bool> forwardMessage(Chat source, Message m, Chat destination) async {
    final text = m.body;
    bool allowed() =>
        source != destination &&
        canForward(source, m) &&
        m.body == text &&
        chatById(destination.id) == destination &&
        destination.open &&
        !destination.sealed &&
        !destination.isDemo &&
        destination.listed;
    if (!allowed()) return false;
    final id = _idFor(destination);
    var body = text;
    if (m.file case final pair?) {
      final file = pair.$1, parts = pair.$2;
      final storage = files;
      if (storage == null) return false;
      final copy = m.kind == MsgKind.added ? newId() : id;
      try {
        final bytes = await storage.read(file, parts);
        if (bytes == null || !allowed()) return false;
        if (m.kind == MsgKind.document &&
            DocumentRef.parse(text)?.matches(bytes) != true) {
          return false;
        }
        final count = await storage.save(
          copy,
          bytes,
          secret: _inVault(destination),
        );
        if (!allowed() || count != parts) {
          await storage.remove(copy);
          return false;
        }
        if (m.kind == MsgKind.added) body = '${AddedRef(copy, count)}';
      } on IOException {
        await storage.remove(copy);
        return false;
      }
    }
    _send(destination, Message(m.kind, body, mine: true, id: id));
    return true;
  }
}
