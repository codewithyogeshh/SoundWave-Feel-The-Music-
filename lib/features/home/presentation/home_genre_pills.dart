part of 'home_screen.dart';

/// Genre/mood pill strip. A tap picks a new genre and starts the TOP TRENDING
/// banner on a random song of that genre, so it never shows the first song.
extension _HomeScreenGenrePills on _HomeScreenState {
  Widget _buildGenrePills(AppTheme activeTheme) {
    return SizedBox(
      height: 64,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 7),
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: _genrePills.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final genre = _genrePills[index];
          final isSelected = genre == _selectedGenre;
          final selectedTextColor = activeTheme.onAccentGradient;
          return Reveal(
            index: index,
            duration: const Duration(milliseconds: 420),
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() {
                  _selectedGenre = genre;
                  // Random song of the new genre, not the first one.
                  _heroTick = Random().nextInt(1 << 20);
                });
                _startHeroRotation();
              },
              child: _buildGenrePill(
                genre: genre,
                isSelected: isSelected,
                activeTheme: activeTheme,
                selectedTextColor: selectedTextColor,
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildGenrePill({
    required String genre,
    required bool isSelected,
    required AppTheme activeTheme,
    required Color selectedTextColor,
  }) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.symmetric(horizontal: 21),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: isSelected ? activeTheme.accentGradient : null,
        color: isSelected ? null : activeTheme.primaryAccent.withValues(alpha: 0.17),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isSelected
              ? Colors.white.withValues(alpha: 0.62)
              : activeTheme.primaryAccent.withValues(alpha: 0.42),
          width: isSelected ? 1.6 : 1.2,
        ),
        boxShadow: isSelected
            ? [
                BoxShadow(
                  color: activeTheme.highlightColor.withValues(alpha: 0.68),
                  blurRadius: 26,
                  spreadRadius: 2,
                  offset: const Offset(0, 8),
                ),
              ]
            : [
                BoxShadow(
                  color: activeTheme.primaryAccent.withValues(alpha: 0.2),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isSelected) ...[
            Icon(Icons.bolt_rounded, size: 15, color: selectedTextColor),
            const SizedBox(width: 5),
          ],
          Text(
            genre,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w700,
              color: isSelected
                  ? selectedTextColor
                  : Colors.white.withValues(alpha: 0.95),
              letterSpacing: isSelected ? -0.2 : 0,
            ),
          ),
        ],
      ),
    );
  }
}
