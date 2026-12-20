import 'package:flame_studio/component_editor/widgets/property_editors/enum_field.dart';
import 'package:flame_studio/component_editor/widgets/property_editors/property_section.dart';
import 'package:flame_studio/repositories/repositories.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yaru/yaru.dart';

/// {@template collision_editor}
/// Edits a [ComponentCollision]: the collision type and whether the hitbox
/// is solid.
/// {@endtemplate}
class const CollisionEditor({
  /// The collision being edited.
  required final ComponentCollision value,

  /// Called with the updated collision.
  required final ValueChanged<ComponentCollision> onChanged,
  super.key,
}) extends StatelessWidget {
  /// {@macro collision_editor}
  this;

  @override
  Widget build(BuildContext context) {
    return PropertySection(
      title: 'Collision',
      children: [
        EnumField<HitboxCollisionType>(
          label: 'Type',
          values: HitboxCollisionType.values,
          value: value.type,
          labelOf: (type) => type.label,
          onChanged: (type) => onChanged(value.copyWith(type: type)),
        ),
        YaruSwitchListTile(
          title: const Text('Solid'),
          subtitle: const Text('Also collides with hitboxes inside it'),
          contentPadding: EdgeInsets.zero,
          value: value.isSolid,
          onChanged: (isSolid) => onChanged(value.copyWith(isSolid: isSolid)),
        ),
      ],
    );
  }
}
