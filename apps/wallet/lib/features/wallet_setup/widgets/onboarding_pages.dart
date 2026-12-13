import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';
import 'package:wallet/features/wallet_setup/widgets/onboarding_drawings.dart';

typedef _OnboardingPage = ({
  OnboardingDrawing Function(Animation<double> loop) buildDrawing,
  String title,
  String details,
});

/// What gnowt does, one swipe at a time, with a bar for how far the user is.
class OnboardingPages extends StatefulWidget {
  const OnboardingPages({super.key});

  @override
  State<OnboardingPages> createState() => _OnboardingPagesState();
}

class _OnboardingPagesState extends State<OnboardingPages> {
  final _pageController = PageController();

  List<_OnboardingPage> get _pages => [
    (
      buildDrawing: WalletFillingDrawing.new,
      title: 'Your gno.land wallet, ready in one tap',
      details: 'No email, no password, no forms.',
    ),
    (
      buildDrawing: ApprovalDrawing.new,
      title: 'Nothing moves\nwithout you',
      details:
          'Every payment waits for your $_biometricsName. Your key is '
          "protected by this phone's secure hardware.",
    ),
    (
      buildDrawing: DailyLimitDrawing.new,
      title: 'A daily limit you choose',
      details:
          'Open a vault whenever you want one. What it pays out each day '
          'stops at your limit, checked on gno.land itself.',
    ),
  ];

  String get _biometricsName => defaultTargetPlatform == TargetPlatform.iOS
      ? 'Face ID or Touch ID'
      : 'fingerprint or face';

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = _pages;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
          child: _buildProgressBar(pages.length),
        ),
        Expanded(
          child: PageView(
            controller: _pageController,
            children: [for (final page in pages) _OnboardingPageView(page)],
          ),
        ),
      ],
    );
  }

  Widget _buildProgressBar(int pageCount) => AnimatedBuilder(
    animation: _pageController,
    builder: (_, _) {
      final page = _pageController.hasClients ? _pageController.page ?? 0 : 0.0;
      return LinearProgressIndicator(
        value: (page + 1) / pageCount,
        minHeight: 4,
        borderRadius: BorderRadius.circular(2),
        color: HomeColors.lavender,
        backgroundColor: HomeColors.charcoal,
        semanticsLabel: 'Introduction',
      );
    },
  );
}

class _OnboardingPageView extends StatefulWidget {
  const _OnboardingPageView(this.page);

  final _OnboardingPage page;

  @override
  State<_OnboardingPageView> createState() => _OnboardingPageViewState();
}

class _OnboardingPageViewState extends State<_OnboardingPageView>
    with SingleTickerProviderStateMixin {
  // Where a still drawing shows its point, for users who reduce motion.
  static const _stillMoment = 0.55;
  static const _minimumWideWidth = 600.0;

  late final _loopController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _loopController.value = _stillMoment;
    } else {
      unawaited(_loopController.repeat());
    }
  }

  @override
  void dispose() {
    _loopController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final isWide =
          constraints.maxWidth >= _minimumWideWidth &&
          constraints.maxWidth > constraints.maxHeight * 1.3;
      final drawing = Padding(
        padding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 130),
          child: ExcludeSemantics(
            child: CustomPaint(
              size: Size.infinite,
              painter: widget.page.buildDrawing(_loopController),
            ),
          ),
        ),
      );
      if (isWide) {
        return Row(
          children: [
            Expanded(child: drawing),
            Expanded(
              child: Center(
                child: SingleChildScrollView(child: _buildWords(context)),
              ),
            ),
          ],
        );
      }
      // Scrolls only when large text leaves the drawing too little room.
      return CustomScrollView(
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Column(
              children: [
                Expanded(child: drawing),
                _buildWords(context),
              ],
            ),
          ),
        ],
      );
    },
  );

  Widget _buildWords(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 420),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          Semantics(
            header: true,
            child: Text(
              widget.page.title,
              textAlign: TextAlign.center,
              style: AppTextStyles.headline(context, color: Colors.white),
            ),
          ),
          Text(
            widget.page.details,
            textAlign: TextAlign.center,
            style: AppTextStyles.baseRegular(
              context,
              color: HomeColors.lavender,
            ),
          ),
        ],
      ),
    ),
  );
}
