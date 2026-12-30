import 'package:flame/game.dart';
import 'package:meta/meta.dart';

var _index = 0;

/// A key that can be used to identify a component and later
/// retrieve it from its [FlameGame] ancestor.
@immutable
class ComponentKey {
  /// Creates a key that is equal to keys with the same name.
  ComponentKey.named(String name) : _internalHash = name.hashCode {
    _names[this] = name;
  }

  /// Creates a key that is unique, each instance will only
  /// be equal to itself.
  ComponentKey.unique() : _internalHash = _index++;

  final int _internalHash;

  /// The names of the named keys, which are not a field since keys can also be
  /// created by implementing this class.
  static final _names = Expando<String>();

  /// The name that [key] was created with, or null if it isn't a named key.
  @internal
  static String? nameOf(ComponentKey key) => _names[key];

  @override
  int get hashCode => _internalHash;

  @override
  bool operator ==(Object other) =>
      other is ComponentKey && other._internalHash == _internalHash;

  @override
  String toString() => 'ComponentKey($_internalHash)';
}
