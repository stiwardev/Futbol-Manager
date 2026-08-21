import 'dart:ui';
import 'package:flutter/material.dart';

/// Generates a deterministic cartoon avatar for a player using DiceBear API.
///
/// The avatar style is "adventurer" (anime/cartoon face) seeded with the
/// player's name, so every player always gets the same unique avatar.
///
/// A frosted-glass glow ring is painted behind the avatar for the
/// "borroso chimba" look.
class PlayerCartoonAvatar extends StatelessWidget {
  final String playerName;
  final String? nationality;
  final String position;
  final int rating;
  final Color positionColor;

  /// Diameter of the avatar circle
  final double size;

  const PlayerCartoonAvatar({
    super.key,
    required this.playerName,
    this.nationality,
    required this.position,
    required this.rating,
    required this.positionColor,
    this.size = 100,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size + 24, // extra space for glow ring
      height: size + 24,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // ── Blurred glow ring (the "borroso" effect) ─────────────────────
          _GlowRing(color: positionColor, size: size + 24),

          // ── Avatar circle ─────────────────────────────────────────────────
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: positionColor, width: 3),
              boxShadow: [
                BoxShadow(
                  color: positionColor.withValues(alpha: 0.5),
                  blurRadius: 16,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: ClipOval(
              child: _ProAvatar(
                playerName: playerName,
                positionColor: positionColor,
                size: size,
              ),
            ),
          ),

          // ── Rating badge (bottom-center) ──────────────────────────────────
          Positioned(bottom: 2, child: _RatingBadge(rating: rating)),
        ],
      ),
    );
  }
}

// ── Glow ring with blur ───────────────────────────────────────────────────────

class _GlowRing extends StatelessWidget {
  final Color color;
  final double size;
  const _GlowRing({required this.color, required this.size});

  @override
  Widget build(BuildContext context) {
    return ImageFiltered(
      imageFilter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: SweepGradient(
            colors: [
              color.withValues(alpha: 0.8),
              color.withValues(alpha: 0.2),
              color.withValues(alpha: 0.8),
              color.withValues(alpha: 0.1),
              color.withValues(alpha: 0.8),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Professional player avatar (pure Flutter, no network) ───────────────────

/// Sleek gradient avatar with bold initials — premium football app style.
/// Unique per player (initials + position color), instant, no CORS issues.
class _ProAvatar extends StatelessWidget {
  final String playerName;
  final Color positionColor;
  final double size;

  const _ProAvatar({
    required this.playerName,
    required this.positionColor,
    required this.size,
  });

  String get _initials {
    // T-11-FIX: nombre vacío o solo espacios → '?' (antes substring(0,1)
    // lanzaba RangeError con name='' o ' ').
    final trimmed = playerName.trim();
    if (trimmed.isEmpty) return '?';
    final parts = trimmed.split(' ');
    if (parts.length == 1) {
      final w = parts[0];
      return w.substring(0, w.length.clamp(1, 2)).toUpperCase();
    }
    final first = parts.first.isNotEmpty ? parts.first[0] : '?';
    final last = parts.last.isNotEmpty ? parts.last[0] : '?';
    return '$first$last'.toUpperCase();
  }

  Color get _lightShade =>
      Color.lerp(positionColor, Colors.white, 0.28) ?? positionColor;

  Color get _darkShade =>
      Color.lerp(positionColor, Colors.black, 0.50) ?? positionColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_lightShade, positionColor, _darkShade],
          stops: const [0.0, 0.5, 1.0],
        ),
      ),
      child: Stack(
        children: [
          // Subtle diagonal highlight stripe
          Positioned(
            top: -size * 0.15,
            right: -size * 0.15,
            child: Transform.rotate(
              angle: 0.5,
              child: Container(
                width: size * 0.5,
                height: size * 1.4,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(size),
                ),
              ),
            ),
          ),
          // Bold initials
          Center(
            child: Text(
              _initials,
              style: TextStyle(
                color: Colors.white,
                fontSize: size * 0.35,
                fontWeight: FontWeight.w900,
                letterSpacing: size * 0.015,
                shadows: [
                  Shadow(
                    color: Colors.black.withValues(alpha: 0.4),
                    blurRadius: 6,
                    offset: const Offset(1, 2),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Rating badge ──────────────────────────────────────────────────────────────

class _RatingBadge extends StatelessWidget {
  final int rating;
  const _RatingBadge({required this.rating});

  Color get _color {
    if (rating >= 85) return const Color(0xFFFFD700); // gold
    if (rating >= 75) return const Color(0xFF10B981); // green
    if (rating >= 65) return const Color(0xFF3B82F6); // blue
    if (rating >= 55) return const Color(0xFF6B7280); // grey
    return const Color(0xFFEF4444); // red
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: _color,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.3),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: _color.withValues(alpha: 0.6),
            blurRadius: 8,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Text(
        '$rating',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

// ── Large hero version for the detail screen ─────────────────────────────────

/// Full-width player hero banner with frosted glass and cartoon avatar.
/// Drop this at the top of the player detail screen instead of the plain header.
class PlayerHeroBanner extends StatelessWidget {
  final String playerName;
  final String? nationality;
  final String position;
  final int rating;
  final Color positionColor;
  final String positionLabel;
  final int age;
  final int? potential;
  final bool isInjured;
  final Color textP;
  final Color textS;
  final Color primary;
  final bool isDark;

  const PlayerHeroBanner({
    super.key,
    required this.playerName,
    this.nationality,
    required this.position,
    required this.rating,
    required this.positionColor,
    required this.positionLabel,
    required this.age,
    this.potential,
    this.isInjured = false,
    required this.textP,
    required this.textS,
    required this.primary,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Stack(
        children: [
          // ── Blurred background splash ──────────────────────────────────
          Positioned.fill(
            child: _BlurredSplash(positionColor: positionColor, isDark: isDark),
          ),

          // ── Content ───────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Avatar + glow
                _buildAvatar(),
                const SizedBox(width: 20),
                // Info
                Expanded(child: _buildInfo()),
              ],
            ),
          ),

          // ── Position colour strip at top ──────────────────────────────
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              height: 4,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [positionColor, positionColor.withValues(alpha: 0.3)],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAvatar() {
    return SizedBox(
      width: 116,
      height: 116,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Glow ring
          ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
            child: Container(
              width: 116,
              height: 116,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    positionColor.withValues(alpha: 0.9),
                    positionColor.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
          // Avatar image
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: positionColor, width: 3),
              boxShadow: [
                BoxShadow(
                  color: positionColor.withValues(alpha: 0.5),
                  blurRadius: 18,
                  spreadRadius: 3,
                ),
              ],
            ),
            child: ClipOval(
              child: _ProAvatar(
                playerName: playerName,
                positionColor: positionColor,
                size: 96,
              ),
            ),
          ),
          // Rating badge
          Positioned(bottom: 4, child: _RatingBadge(rating: rating)),
        ],
      ),
    );
  }

  Widget _buildInfo() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          playerName,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w900,
            color: textP,
            height: 1.1,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            if (nationality != null && nationality!.isNotEmpty) ...[
              Text(nationality!, style: const TextStyle(fontSize: 16)),
              const SizedBox(width: 6),
            ],
            Icon(Icons.cake_outlined, size: 13, color: textS),
            const SizedBox(width: 3),
            Text('$age años', style: TextStyle(fontSize: 13, color: textS)),
          ],
        ),
        const SizedBox(height: 12),
        // Badges row
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _badge(positionLabel, positionColor, Colors.white),
            if (potential != null)
              _badge(
                '↑ $potential',
                primary.withValues(alpha: 0.15),
                primary,
                border: primary.withValues(alpha: 0.4),
              ),
            if (isInjured)
              _badge(
                '🏥 Lesionado',
                const Color(0xFFEF4444).withValues(alpha: 0.15),
                const Color(0xFFEF4444),
                border: const Color(0xFFEF4444).withValues(alpha: 0.4),
              ),
          ],
        ),
      ],
    );
  }

  Widget _badge(String label, Color bg, Color fg, {Color? border}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: border != null ? Border.all(color: border) : null,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: fg,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

// ── Blurred background splash ─────────────────────────────────────────────────

class _BlurredSplash extends StatelessWidget {
  final Color positionColor;
  final bool isDark;
  const _BlurredSplash({required this.positionColor, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final base = isDark ? const Color(0xFF111827) : const Color(0xFFF0F5FF);
    return Stack(
      fit: StackFit.expand,
      children: [
        // Base card colour
        Container(color: base),
        // Coloured glow blobs (decorative)
        Positioned(
          right: -40,
          top: -40,
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 40, sigmaY: 40),
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: positionColor.withValues(alpha: isDark ? 0.3 : 0.15),
              ),
            ),
          ),
        ),
        Positioned(
          left: -20,
          bottom: -30,
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 35, sigmaY: 35),
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: positionColor.withValues(alpha: isDark ? 0.2 : 0.1),
              ),
            ),
          ),
        ),
        // Subtle gradient overlay
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                positionColor.withValues(alpha: isDark ? 0.08 : 0.05),
                Colors.transparent,
              ],
            ),
          ),
        ),
      ],
    );
  }
}
