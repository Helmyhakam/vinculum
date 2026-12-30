/// The editable expression tree: a row of atoms, some of which hold rows.
library;

sealed class Atom {
  String toText();
}

/// One key press: a digit, operator, name, or function such as `sin(`.
final class Sym extends Atom {
  Sym(this.token);

  final String token;

  @override
  String toText() => switch (token) {
        'ℯ' => 'e',
        'e' => 'var_e',
        'ᴇ' => 'E',
        _ => token,
      };
}

enum TemplateKind {
  fraction(2),
  mixed(3),
  power(1),
  sqrt(1),
  root(2),
  abs(1),
  logBase(2),
  sum(3),
  product(3),
  integral(3),
  derivative(2);

  const TemplateKind(this.slotCount);
  final int slotCount;
}

/// A two-dimensional construct. Slot order is the cursor order.
final class Template extends Atom {
  Template(this.kind)
      : slots = List.generate(kind.slotCount, (_) => SlotRow());

  final TemplateKind kind;
  final List<SlotRow> slots;

  bool get isEmpty => slots.every((s) => s.atoms.isEmpty);

  @override
  String toText() {
    final s = [for (final slot in slots) slot.toText()];
    return switch (kind) {
      TemplateKind.fraction => '((${s[0]})÷(${s[1]}))',
      TemplateKind.mixed => '((${s[0]})+(${s[1]})÷(${s[2]}))',
      TemplateKind.power => '^(${s[0]})',
      TemplateKind.logBase => 'log(${s.join(',')})',
      TemplateKind.derivative => 'deriv(${s.join(',')})',
      _ => '${kind.name}(${s.join(',')})',
    };
  }
}

/// Named SlotRow to avoid clashing with Flutter's Row widget.
final class SlotRow {
  SlotRow([List<Atom>? atoms]) : atoms = atoms ?? [];

  final List<Atom> atoms;

  String toText() => atoms.map((a) => a.toText()).join();
}
