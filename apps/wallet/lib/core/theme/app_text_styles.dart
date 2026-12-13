import 'package:flutter/material.dart';

/// Every text style in the app, so a change here reaches all its screens.
class AppTextStyles {
  AppTextStyles._();

  static const double _xsSize = 12;
  static const double _smSize = 13;
  static const double _baseSize = 15;
  static const double _mdSize = 17;
  static const double _lgSize = 19;
  static const double _xlSize = 24;
  static const double _headlineSize = 34;
  static const double _xxlSize = 62;

  static const FontWeight _regular = FontWeight.w400;
  static const FontWeight _medium = FontWeight.w500;
  static const FontWeight _semiBold = FontWeight.w600;
  static const FontWeight _extraBold = FontWeight.w800;

  // Built on the theme's body text, so a font set on the theme applies here.
  static TextStyle _baseStyle(
    BuildContext context, {
    required double fontSize,
    required double letterSpacing,
    FontWeight? weight,
    Color? color,
    double? height,
  }) => Theme.of(context).textTheme.bodyMedium!.copyWith(
    fontSize: fontSize,
    fontWeight: weight ?? _regular,
    color: color ?? Colors.black,
    height: height,
    letterSpacing: letterSpacing,
  );

  // Extra small (12px)
  static TextStyle xs(
    BuildContext context, {
    FontWeight? weight,
    Color? color,
  }) => _baseStyle(
    context,
    fontSize: _xsSize,
    letterSpacing: -0.1,
    weight: weight,
    color: color,
  );

  static TextStyle xsRegular(BuildContext context, {Color? color}) =>
      xs(context, weight: _regular, color: color);

  static TextStyle xsMedium(BuildContext context, {Color? color}) =>
      xs(context, weight: _medium, color: color);

  // Small (13px)
  static TextStyle sm(
    BuildContext context, {
    FontWeight? weight,
    Color? color,
  }) => _baseStyle(
    context,
    fontSize: _smSize,
    letterSpacing: -0.1,
    weight: weight,
    color: color,
  );

  static TextStyle smRegular(BuildContext context, {Color? color}) =>
      sm(context, weight: _regular, color: color);

  static TextStyle smMedium(BuildContext context, {Color? color}) =>
      sm(context, weight: _medium, color: color);

  static TextStyle smSemiBold(BuildContext context, {Color? color}) =>
      sm(context, weight: _semiBold, color: color);

  // Base (15px)
  static TextStyle base(
    BuildContext context, {
    FontWeight? weight,
    Color? color,
  }) => _baseStyle(
    context,
    fontSize: _baseSize,
    letterSpacing: -0.2,
    weight: weight,
    color: color,
  );

  static TextStyle baseRegular(BuildContext context, {Color? color}) =>
      base(context, weight: _regular, color: color);

  static TextStyle baseMedium(BuildContext context, {Color? color}) =>
      base(context, weight: _medium, color: color);

  static TextStyle baseSemiBold(BuildContext context, {Color? color}) =>
      base(context, weight: _semiBold, color: color);

  // Medium (17px)
  static TextStyle md(
    BuildContext context, {
    FontWeight? weight,
    Color? color,
  }) => _baseStyle(
    context,
    fontSize: _mdSize,
    letterSpacing: -0.4,
    weight: weight,
    color: color,
    height: 1.12,
  );

  static TextStyle mdSemiBold(BuildContext context, {Color? color}) =>
      md(context, weight: _semiBold, color: color);

  // Large (19px)
  static TextStyle lg(
    BuildContext context, {
    FontWeight? weight,
    Color? color,
  }) => _baseStyle(
    context,
    fontSize: _lgSize,
    letterSpacing: -0.6,
    weight: weight,
    color: color,
  );

  static TextStyle lgMedium(BuildContext context, {Color? color}) =>
      lg(context, weight: _medium, color: color);

  // Extra large (24px)
  static TextStyle xl(
    BuildContext context, {
    FontWeight? weight,
    Color? color,
  }) => _baseStyle(
    context,
    fontSize: _xlSize,
    letterSpacing: -0.5,
    weight: weight,
    color: color,
    height: 1,
  );

  static TextStyle xlSemiBold(BuildContext context, {Color? color}) =>
      xl(context, weight: _semiBold, color: color);

  // Headline (34px), for the onboarding and a send's amount
  static TextStyle headline(BuildContext context, {Color? color}) => _baseStyle(
    context,
    fontSize: _headlineSize,
    letterSpacing: -1.2,
    weight: _extraBold,
    color: color,
    height: 1.02,
  );

  // 2XL (62px)
  static TextStyle xxl(
    BuildContext context, {
    FontWeight? weight,
    Color? color,
  }) => _baseStyle(
    context,
    fontSize: _xxlSize,
    letterSpacing: -3,
    weight: weight,
    color: color,
    height: 1,
  );

  static TextStyle xxlSemiBold(BuildContext context, {Color? color}) =>
      xxl(context, weight: _semiBold, color: color);

  // The theme's own styles, for the send and import screens
  static TextStyle titleMedium(BuildContext context) =>
      Theme.of(context).textTheme.titleMedium!;

  static TextStyle labelLarge(BuildContext context) =>
      Theme.of(context).textTheme.labelLarge!;

  static TextStyle error(BuildContext context) => Theme.of(
    context,
  ).textTheme.bodyMedium!.copyWith(color: Theme.of(context).colorScheme.error);
}
