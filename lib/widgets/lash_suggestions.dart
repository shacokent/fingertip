import 'package:flutter/material.dart';

import '../services/lash_map.dart';
import '../services/photo_makeup.dart';
import 'lash_stage.dart';

/// Three previews of the same eye, all rendered from the editor's source.
/// Using one crop across the strip makes lengths and silhouettes comparable.
class LashSuggestions extends StatelessWidget {
  const LashSuggestions({
    super.key,
    required this.photo,
    required this.designs,
    required this.styles,
    required this.selected,
    required this.onSelected,
    this.onlyRight,
  });

  final MakeupPhoto photo;
  final List<MakeupDesign> designs;
  final List<int> styles;
  final int selected;
  final ValueChanged<int> onSelected;
  final bool? onlyRight;

  bool get _right {
    if (onlyRight case final side?) return side;
    // An unchanged eye can already wear one of the proposed styles. Check
    // all three designs before choosing the eye to show.
    bool matches(bool right) {
      for (var i = 0; i < styles.length; i++) {
        final layer = designs[i].lash(right);
        if (layer.amount == 0 || layer.style != styles[i]) return false;
      }
      return true;
    }

    return !matches(false) && matches(true);
  }

  @override
  Widget build(BuildContext context) {
    assert(designs.length == 3 && styles.length == 3);
    assert(selected >= 0 && selected < designs.length);
    final right = _right;
    return LayoutBuilder(
      builder: (context, box) {
        final gap = box.maxWidth < 320 ? 6.0 : 10.0;
        final height = (box.maxWidth * .31).clamp(100.0, 116.0);
        return SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (int i = 0; i < designs.length; i++) ...[
                if (i > 0) SizedBox(width: gap),
                Expanded(child: _option(i, right)),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _option(int index, bool right) {
    const wine = Color(0xff803e50);
    const ink = Color(0xff453638);
    final active = index == selected;
    final name = LashMapSpec.forStyle(styles[index]).title;
    void choose() => onSelected(index);
    return Semantics(
      label: '${index == 0 ? "推荐，" : ""}$name，画面${right ? "右" : "左"}眼',
      selected: active,
      button: true,
      inMutuallyExclusiveGroup: true,
      onTap: choose,
      excludeSemantics: true,
      child: Material(
        color: active ? const Color(0xffffe8eb) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(15),
          side: BorderSide(
            color: active ? wine : const Color(0xffe8dcde),
            width: active ? 1.7 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('lash-option-$index'),
          onTap: choose,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    RepaintBoundary(
                      child: LayoutBuilder(
                        builder: (_, box) => CustomPaint(
                          painter: LashEyePainter(
                            photo,
                            designs[index],
                            eyeFrame(
                              photo,
                              box.biggest,
                              right,
                              coverage: .72,
                            ).shift(
                              Offset(
                                box.maxWidth * (right ? -.04 : .04),
                                box.maxHeight * .115,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (index == 0)
                      Positioned(
                        left: 0,
                        top: 0,
                        child: DecoratedBox(
                          decoration: const BoxDecoration(
                            color: Color(0xe9793449),
                            borderRadius: BorderRadius.only(
                              bottomRight: Radius.circular(9),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(8, 3, 7, 3),
                            child: MediaQuery.withClampedTextScaling(
                              maxScaleFactor: 1.15,
                              child: const Text(
                                '推荐',
                                style: TextStyle(
                                  height: 1.16,
                                  fontSize: 11,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (active)
                      const Positioned(
                        top: 5,
                        right: 5,
                        child: CircleAvatar(
                          radius: 9,
                          backgroundColor: Colors.white,
                          child: Icon(
                            Icons.check_rounded,
                            color: wine,
                            size: 16,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(
                height: 31,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 4,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      name,
                      style: TextStyle(
                        color: active ? wine : ink,
                        fontSize: 13,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
