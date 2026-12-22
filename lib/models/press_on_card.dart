import 'press_on.dart';

/// Only explicitly approved designs are reachable from the try-on editor.
/// Positions on each row run from 1 to 5, independent of finger order.
enum PressOnCard {
  lagoon('02', PressOnKit.lagoon),
  starlight('10', PressOnKit.starlight),
  butter('12', PressOnKit.butter),
  duet('16+17', PressOnKit.duet),
  garnet('01', PressOnKit.garnet),
  silk('03', PressOnKit.silk),
  sky('04', PressOnKit.sky),
  kiss('05', PressOnKit.kiss),
  ruby('06', PressOnKit.ruby),
  blush('07', PressOnKit.blush),
  lace('08', PressOnKit.lace),
  opal('09', PressOnKit.opal),
  tulle('11', PressOnKit.tulle),
  frost('13', PressOnKit.frost),
  bow('14', PressOnKit.bow),
  glaze('15', PressOnKit.glaze),
  pearl('18', PressOnKit.pearl);

  const PressOnCard(this.code, this.first);
  final String code;
  final PressOnKit first;
  PressOnKit forHand(TipHand hand) => first.forHand(hand);

  static final kits = List<PressOnKit>.unmodifiable({
    for (final card in values)
      for (final hand in TipHand.values) card.forHand(hand),
  });
}

extension PressOnKitCard on PressOnKit {
  bool get published => isScanned || PressOnCard.kits.contains(this);
  PressOnCard get card =>
      PressOnCard.values.firstWhere((c) => c.first == forHand(TipHand.left));
  String get cardLabel => switch (this) {
    PressOnKit.duet => '16',
    PressOnKit.azure => '17',
    _ => isScanned ? '自制' : card.code,
  };
}
