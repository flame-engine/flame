import 'package:flame_studio/app/view/app_theme.dart';
import 'package:flame_studio/home/home.dart';
import 'package:flame_studio/repositories/repositories.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yaru/yaru.dart';

/// {@template app}
/// The root widget of the Flame Studio.
/// {@endtemplate}
class const App({
  /// The repository used to open projects.
  required final ProjectRepository projectRepository,

  /// The repository used to manage the components of a project.
  required final ComponentRepository componentRepository,

  /// The repository used to keep the editor preferences.
  required final EditorPreferencesRepository editorPreferencesRepository,
  super.key,
}) extends StatelessWidget {
  /// {@macro app}
  this;

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: projectRepository),
        RepositoryProvider.value(value: componentRepository),
        RepositoryProvider.value(value: editorPreferencesRepository),
      ],
      child: YaruTheme(
        data: AppTheme.yaru,
        child: MaterialApp(
          title: 'Flame Studio',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          home: const HomePage(),
        ),
      ),
    );
  }
}
