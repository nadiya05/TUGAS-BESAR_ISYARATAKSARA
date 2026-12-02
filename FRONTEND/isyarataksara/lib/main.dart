import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'data/datasources/model_remote_datasource.dart';
import 'data/datasources/on_device_ai_datasource.dart';
import 'data/repositories/gesture_repository_impl.dart';
import 'domain/usecases/predict_on_device_gesture_usecase.dart';
import 'domain/usecases/speak_word_usecase.dart';
import 'domain/usecases/sync_and_load_model_usecase.dart';
import 'domain/entities/word_predictor.dart';
import 'presentation/cubit/detection_cubit.dart';
import 'presentation/cubit/model_sync_cubit.dart';
import 'presentation/pages/onboarding_page.dart';
import 'core/theme/app_colors.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dictionaryJson = await rootBundle.loadString(
    'assets/dictionary/kamus_indonesia.json',
  );
  runApp(
    IsyaratAksaraApp(
      wordPredictor: WordPredictor.fromJson(
        jsonDecode(dictionaryJson) as Map<String, dynamic>,
      ),
    ),
  );
}

class IsyaratAksaraApp extends StatelessWidget {
  const IsyaratAksaraApp({super.key, this.wordPredictor});
  final WordPredictor? wordPredictor;

  @override
  Widget build(BuildContext context) {
    final aiDataSource = OnDeviceAiDataSource();
    final modelRemoteDataSource = ModelRemoteDataSource(client: http.Client());
    final repository = GestureRepositoryImpl(
      aiDataSource: aiDataSource,
      modelRemoteDataSource: modelRemoteDataSource,
      getApplicationDirectory: getApplicationDocumentsDirectory,
    );
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: repository),
        RepositoryProvider(create: (_) => SpeakWordUseCase(FlutterTts())),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider(
            create: (_) => ModelSyncCubit(SyncAndLoadModelUseCase(repository)),
          ),
          BlocProvider(
            create: (_) => DetectionCubit(
              PredictOnDeviceGestureUseCase(repository),
              wordPredictor ?? WordPredictor([]),
            ),
          ),
        ],
        child: MaterialApp(
          title: 'IsyaratAksara',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            scaffoldBackgroundColor: AppColors.background,
            colorScheme: ColorScheme.fromSeed(seedColor: AppColors.teal),
            textTheme: GoogleFonts.poppinsTextTheme(),
            fontFamily: GoogleFonts.poppins().fontFamily,
          ),
          home: const OnboardingPage(),
        ),
      ),
    );
  }
}
