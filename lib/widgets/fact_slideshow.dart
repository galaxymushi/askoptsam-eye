import 'dart:async';

import 'package:flutter/material.dart';

import '../content/eye_facts.dart';

/// Shows one fact at a time and moves to the next on its own, so a reader meets
/// the whole library one fact after another instead of scrolling a wall.
///
/// It never auto-advances when the system asks for reduced motion: that reader
/// (often a screen-reader user) keeps full manual control with the page view.
class FactSlideshow extends StatefulWidget {
  const FactSlideshow({
    super.key,
    required this.facts,
    required this.itemBuilder,
    this.interval = const Duration(seconds: 10),
  });

  final List<EyeFact> facts;
  final Widget Function(BuildContext context, EyeFact fact) itemBuilder;
  final Duration interval;

  @override
  State<FactSlideshow> createState() => _FactSlideshowState();
}

class _FactSlideshowState extends State<FactSlideshow> {
  final PageController _controller = PageController();
  Timer? _timer;
  int _index = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _restart();
  }

  @override
  void didUpdateWidget(FactSlideshow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.facts.length != widget.facts.length ||
        oldWidget.interval != widget.interval) {
      _restart();
    }
  }

  void _restart() {
    _timer?.cancel();
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    if (reduceMotion || widget.facts.length < 2) return;
    _timer = Timer.periodic(widget.interval, (_) {
      if (!mounted || !_controller.hasClients) return;
      final next = (_index + 1) % widget.facts.length;
      _controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = widget.facts.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: PageView.builder(
            key: const Key('fact-slideshow'),
            controller: _controller,
            itemCount: total,
            onPageChanged: (index) => setState(() => _index = index),
            itemBuilder: (context, index) =>
                widget.itemBuilder(context, widget.facts[index]),
          ),
        ),
        const SizedBox(height: 8),
        // A counter instead of thirty dots: it stays readable at 3x text.
        Semantics(
          liveRegion: true,
          label: '${_index + 1} / $total',
          child: ExcludeSemantics(
            child: Text(
              '${_index + 1} / $total',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
