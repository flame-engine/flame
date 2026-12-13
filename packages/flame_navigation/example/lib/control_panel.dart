import 'package:flame_navigation/flame_navigation.dart';
import 'package:flame_navigation_example/navigation_example.dart';
import 'package:material_ui/material_ui.dart';

/// Chooses which agents move when the world is tapped, and turns each of the
/// navigation debug views on and off, so that they can be looked at one at a
/// time.
class const ControlPanel({
  required final NavigationWorld world,
  super.key,
}) extends StatefulWidget {
  @override
  State<ControlPanel> createState() => _ControlPanelState();
}

class _ControlPanelState() extends State<ControlPanel> {
  /// Whether the list of debug views is shown, so that the panel can be
  /// folded away from the part of the world that it covers.
  bool _expanded = true;

  NavigationRegion get _region => widget.world.region;

  List<ExampleAgent> get _agents => widget.world.agents;

  NavigationDebug get _debug => _region.debug;

  void _setDebugMode(bool value) {
    setState(() {
      _region.debugMode = value;
      for (final agent in _agents) {
        agent.agent.debugMode = value;
      }
    });
  }

  void _setFlag(NavigationDebugFlag flag, bool value) {
    setState(() {
      if (value) {
        _debug.flags.add(flag);
      } else {
        _debug.flags.remove(flag);
      }
    });
  }

  void _setFlags(Set<NavigationDebugFlag> flags) {
    setState(() {
      _debug.flags
        ..clear()
        ..addAll(flags);
    });
  }

  void _setClearanceAgentType(NavigationAgentType? agentType) {
    setState(() => _debug.clearanceAgentType = agentType);
  }

  @override
  Widget build(BuildContext context) {
    final debugMode = _region.debugMode;
    final agentTypes = {for (final agent in _agents) agent.agent.agentType};
    return Align(
      alignment: Alignment.topRight,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Card(
          color: const Color(0xDD2C313A),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220),
            child: SingleChildScrollView(
              child: ListTileTheme(
                dense: true,
                textColor: Colors.white,
                iconColor: Colors.white70,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: Text(
                        'Move',
                        style: TextStyle(color: Colors.white70),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                      child: Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          for (final agent in _agents)
                            FilterChip(
                              avatar: CircleAvatar(
                                backgroundColor: agent.color,
                              ),
                              label: Text(
                                'r ${agent.agent.agentType.radius.round()}',
                              ),
                              selected: agent.isSelected,
                              onSelected: (value) =>
                                  setState(() => agent.isSelected = value),
                            ),
                        ],
                      ),
                    ),
                    ListTile(
                      title: const Text('Debug mode'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Switch(value: debugMode, onChanged: _setDebugMode),
                          if (debugMode)
                            IconButton(
                              tooltip: _expanded ? 'Fold' : 'Unfold',
                              icon: Icon(
                                _expanded
                                    ? Icons.expand_less
                                    : Icons.expand_more,
                              ),
                              onPressed: () =>
                                  setState(() => _expanded = !_expanded),
                            ),
                        ],
                      ),
                    ),
                    if (debugMode && _expanded) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Wrap(
                          children: [
                            TextButton(
                              onPressed: () =>
                                  _setFlags(NavigationDebug.allFlags),
                              child: const Text('All'),
                            ),
                            TextButton(
                              onPressed: () => _setFlags({}),
                              child: const Text('None'),
                            ),
                            TextButton(
                              onPressed: () =>
                                  _setFlags(NavigationDebug.defaultFlags),
                              child: const Text('Default'),
                            ),
                          ],
                        ),
                      ),
                      for (final flag in NavigationDebugFlag.values)
                        CheckboxListTile(
                          title: Text(flag.name),
                          value: _debug.has(flag),
                          visualDensity: VisualDensity.compact,
                          onChanged: (value) => _setFlag(flag, value ?? false),
                        ),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                        child: Text(
                          'clearance shows',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: [
                            ChoiceChip(
                              label: const Text('heat map'),
                              selected: _debug.clearanceAgentType == null,
                              onSelected: (_) => _setClearanceAgentType(null),
                            ),
                            for (final agentType in agentTypes)
                              ChoiceChip(
                                label: Text('r ${agentType.radius.round()}'),
                                selected:
                                    _debug.clearanceAgentType == agentType,
                                onSelected: (_) =>
                                    _setClearanceAgentType(agentType),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
