import 'package:motoya/presentation/core/theme/app_colors.dart';
import 'package:flutter/material.dart';

/// Passenger avatars (RN-73). Passengers can only pick one of these; they
/// never upload their own photo.
///
/// The emoji are placeholders until the illustrated avatar set is designed.
/// Swap [emoji] for an asset path then; the ids must stay stable because they
/// are stored in the user's profile.
class Avatar {
  const Avatar(this.id, this.label, this.emoji, this.background);

  final String id;
  final String label;
  final String emoji;
  final Color background;
}

const avatars = <Avatar>[
  Avatar('llama', 'Llama', '🦙', Color(0xFFFFEDD5)),
  Avatar('condor', 'Cóndor', '🦅', Color(0xFFE0E7FF)),
  Avatar('fox', 'Zorro andino', '🦊', Color(0xFFFFE4D6)),
  Avatar('bear', 'Oso de anteojos', '🐻', Color(0xFFF1E7DD)),
  Avatar('helmet', 'Casco', '⛑️', Color(0xFFFDE2E2)),
  Avatar('motorbike', 'Moto', '🏍️', Color(0xFFE5E7EB)),
  Avatar('scooter', 'Scooter', '🛵', Color(0xFFDBEAFE)),
  Avatar('sun', 'Inti', '🌞', Color(0xFFFEF3C7)),
  Avatar('mountain', 'Montaña', '🏔️', Color(0xFFE0F2FE)),
  Avatar('corn', 'Maíz', '🌽', Color(0xFFFEF9C3)),
  Avatar('cactus', 'Cactus', '🌵', AppColors.positiveSoft),
  Avatar('hummingbird', 'Picaflor', '🐦', AppColors.positiveSoft),
  Avatar('cap', 'Gorra', '🧢', Color(0xFFDBEAFE)),
  Avatar('guitar', 'Guitarra', '🎸', Color(0xFFFFE4E6)),
  Avatar('star', 'Estrella', '⭐', Color(0xFFFEF3C7)),
  Avatar('rainbow', 'Arcoíris', '🌈', Color(0xFFF3E8FF)),
];

Avatar avatarById(String id) =>
    avatars.firstWhere((a) => a.id == id, orElse: () => avatars.first);

class AvatarCircle extends StatelessWidget {
  const AvatarCircle({super.key, required this.avatar, this.size = 56});

  final Avatar avatar;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Avatar ${avatar.label}',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: avatar.background,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Text(
          avatar.emoji,
          style: TextStyle(fontSize: size * 0.5, height: 1),
        ),
      ),
    );
  }
}
