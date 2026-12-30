import 'slots.dart';

/// Which template atom was entered, and which of its slots.
typedef CursorStep = ({int atom, int slot});

class Editor {
  SlotRow _root = SlotRow();
  final List<CursorStep> _path = [];
  int _offset = 0;

  SlotRow get root => _root;
  List<CursorStep> get path => List.unmodifiable(_path);
  int get offset => _offset;

  SlotRow get row => _rowAt(_path.length);

  SlotRow _rowAt(int depth) {
    var r = _root;
    for (final step in _path.take(depth)) {
      r = (r.atoms[step.atom] as Template).slots[step.slot];
    }
    return r;
  }

  Template get _parent =>
      _rowAt(_path.length - 1).atoms[_path.last.atom] as Template;

  void insert(String token) => row.atoms.insert(_offset++, Sym(token));

  /// Inserts a template. [fill] pre-populates the first slot (x², x⁻¹).
  void insertTemplate(TemplateKind kind, {List<String> fill = const []}) {
    final current = row;
    final template = Template(kind);
    template.slots.first.atoms.addAll(fill.map(Sym.new));
    if (kind == TemplateKind.fraction && fill.isEmpty) {
      final start = _operandStart(current);
      template.slots.first.atoms
          .addAll(current.atoms.sublist(start, _offset));
      current.atoms.removeRange(start, _offset);
      _offset = start;
    }
    current.atoms.insert(_offset, template);
    final empty = template.slots.indexWhere((s) => s.atoms.isEmpty);
    if (empty < 0) {
      _offset++;
    } else {
      _path.add((atom: _offset, slot: empty));
      _offset = 0;
    }
  }

  /// Start of the number, name or template just before the cursor.
  int _operandStart(SlotRow r) {
    if (_offset == 0) return 0;
    final previous = r.atoms[_offset - 1];
    if (previous is Template) {
      return previous.kind == TemplateKind.power ? _offset : _offset - 1;
    }
    bool isDigit(Atom a) => a is Sym && RegExp(r'^[0-9.]$').hasMatch(a.token);
    var i = _offset;
    while (i > 0 && isDigit(r.atoms[i - 1])) {
      i--;
    }
    final isName = previous is Sym &&
        RegExp(r'^([a-z]|π|ℯ|Ans|PreAns)$').hasMatch(previous.token);
    return i == _offset && isName ? _offset - 1 : i;
  }

  void moveRight() {
    final current = row;
    if (_offset < current.atoms.length) {
      if (current.atoms[_offset] is Template) {
        _path.add((atom: _offset, slot: 0));
        _offset = 0;
      } else {
        _offset++;
      }
    } else if (_path.isNotEmpty) {
      final step = _path.last;
      if (step.slot + 1 < _parent.slots.length) {
        _path.last = (atom: step.atom, slot: step.slot + 1);
        _offset = 0;
      } else {
        _path.removeLast();
        _offset = step.atom + 1;
      }
    }
  }

  void moveLeft() {
    if (_offset > 0) {
      final previous = row.atoms[_offset - 1];
      if (previous is Template) {
        _path.add((atom: _offset - 1, slot: previous.slots.length - 1));
        _offset = previous.slots.last.atoms.length;
      } else {
        _offset--;
      }
    } else if (_path.isNotEmpty) {
      final step = _path.last;
      if (step.slot > 0) {
        _path.last = (atom: step.atom, slot: step.slot - 1);
        _offset = row.atoms.length;
      } else {
        _path.removeLast();
        _offset = step.atom;
      }
    }
  }

  /// Moves between numerator and denominator. Returns false if not in one.
  bool moveVertical({required bool up}) {
    for (var depth = _path.length - 1; depth >= 0; depth--) {
      final step = _path[depth];
      final template = _rowAt(depth).atoms[step.atom] as Template;
      if (template.kind != TemplateKind.fraction) continue;
      final target = up ? 0 : 1;
      if (step.slot == target) continue;
      _path.length = depth + 1;
      _path.last = (atom: step.atom, slot: target);
      final length = row.atoms.length;
      if (_offset > length) _offset = length;
      return true;
    }
    return false;
  }

  /// Never merges slot contents, which would silently change the value.
  void backspace() {
    if (_offset > 0) {
      final previous = row.atoms[_offset - 1];
      if (previous is Template && !previous.isEmpty) {
        moveLeft();
      } else {
        row.atoms.removeAt(--_offset);
      }
    } else if (_path.isNotEmpty) {
      if (_parent.isEmpty) {
        final step = _path.removeLast();
        _offset = step.atom;
        row.atoms.removeAt(_offset);
      } else {
        moveLeft();
      }
    }
  }

  void load(SlotRow content) {
    _root = content;
    _path.clear();
    _offset = content.atoms.length;
  }

  void clear() => load(SlotRow());
}
