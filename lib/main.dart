import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:pitch_detector_dart/pitch_detector.dart';

void main() {
  runApp(const TunerApp());
}

class InstrumentInfo {
  final String name;
  final List<String> strings;

  const InstrumentInfo(this.name, this.strings);
}

const List<InstrumentInfo> availableInstruments = [
  InstrumentInfo('Guitarra', ['E2', 'A2', 'D3', 'G3', 'B3', 'E4']),
  InstrumentInfo('Bajo', ['E1', 'A1', 'D2', 'G2']),
  InstrumentInfo('Ukelele', ['G4', 'C4', 'E4', 'A4']),
  InstrumentInfo('Violín', ['G3', 'D4', 'A4', 'E5']),
];

class TunerApp extends StatelessWidget {
  const TunerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Afinador Lite',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF1E1E2C),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF6C63FF),
          secondary: Color(0xFF03DAC6),
        ),
        textTheme: GoogleFonts.outfitTextTheme(
          Theme.of(context).textTheme,
        ).apply(bodyColor: Colors.white, displayColor: Colors.white),
        useMaterial3: true,
      ),
      home: const TunerScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class TunerScreen extends StatefulWidget {
  const TunerScreen({super.key});

  @override
  State<TunerScreen> createState() => _TunerScreenState();
}

class _TunerScreenState extends State<TunerScreen> {
  final AudioRecorder _audioRecorder = AudioRecorder();
  StreamSubscription<Uint8List>? _micSubscription;
  late PitchDetector _pitchDetector;

  bool _isRecording = false;
  double _pitch = 0.0;
  String _note = '-';
  double _cents = 0.0;
  String _status = 'Listo para afinar';

  final int _sampleRate = 44100;
  int _selectedInstrumentIndex = 0;
  final List<int> _audioBuffer = [];

  @override
  void initState() {
    super.initState();
    _pitchDetector = PitchDetector(
      audioSampleRate: _sampleRate.toDouble(),
      bufferSize: 2048,
    );
  }

  Future<void> _startRecording() async {
    final status = await Permission.microphone.request();
    if (status != PermissionStatus.granted) {
      setState(() {
        _status = 'Micrófono denegado';
      });
      return;
    }

    if (await _audioRecorder.hasPermission()) {
      final stream = await _audioRecorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: 44100,
          numChannels: 1,
        ),
      );

      _micSubscription = stream.listen((data) {
        if (data.isNotEmpty) {
          _processAudioData(data);
        }
      });

      setState(() {
        _isRecording = true;
        _status = 'Escuchando...';
      });
    }
  }

  void _processAudioData(Uint8List data) {
    _audioBuffer.addAll(data);

    if (_audioBuffer.length >= 4096) {
      final bufferToProcess = Uint8List.fromList(_audioBuffer.sublist(0, 4096));
      _audioBuffer.removeRange(0, 4096);

      _pitchDetector.getPitchFromIntBuffer(bufferToProcess).then((result) {
        if (result.pitched && result.pitch > 0) {
          final freq = result.pitch;
          final noteInfo = _getNoteInfoFromPitch(freq);
          if (mounted) {
            setState(() {
              _pitch = freq;
              _note = noteInfo['note'] as String;
              _cents = noteInfo['cents'] as double;
            });
          }
        }
      });
    }
  }

  void _toggleRecording() {
    if (_isRecording) {
      _stopRecording();
    } else {
      _startRecording();
    }
  }

  void _stopRecording() async {
    _micSubscription?.cancel();
    await _audioRecorder.stop();
    setState(() {
      _isRecording = false;
      _status = 'Pausado';
    });
  }

  Map<String, dynamic> _getNoteInfoFromPitch(double frequency) {
    if (frequency <= 0) return {'note': '-', 'cents': 0.0};
    final notes = [
      'C',
      'C#',
      'D',
      'D#',
      'E',
      'F',
      'F#',
      'G',
      'G#',
      'A',
      'A#',
      'B',
    ];

    final double noteNumber = 12 * (log(frequency / 440.0) / ln2) + 69;
    final int roundedNote = noteNumber.round();

    if (roundedNote < 0) return {'note': '-', 'cents': 0.0};

    final int octave = (roundedNote / 12).floor() - 1;
    final int noteIndex = roundedNote % 12;

    final double expectedFreq = 440.0 * pow(2.0, (roundedNote - 69) / 12.0);
    final double cents = 1200 * log(frequency / expectedFreq) / ln2;

    return {'note': '${notes[noteIndex]}$octave', 'cents': cents};
  }

  @override
  void dispose() {
    _micSubscription?.cancel();
    _audioRecorder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 20),
            Text(
              'Afinador Lite',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.secondary,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              _status,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.6),
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 20),
            _buildInstrumentSelector(),
            const SizedBox(height: 20),
            Expanded(child: _buildStringsView()),
            _buildMainTunerCircle(),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 30),
              child: GestureDetector(
                onTap: _toggleRecording,
                child: Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _isRecording
                        ? Colors.redAccent
                        : Theme.of(context).colorScheme.primary,
                    boxShadow: [
                      BoxShadow(
                        color:
                            (_isRecording
                                    ? Colors.redAccent
                                    : Theme.of(context).colorScheme.primary)
                                .withValues(alpha: 0.4),
                        blurRadius: 20,
                        spreadRadius: 5,
                      ),
                    ],
                  ),
                  child: Icon(
                    _isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                    color: Colors.white,
                    size: 40,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInstrumentSelector() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(availableInstruments.length, (index) {
          final isSelected = index == _selectedInstrumentIndex;
          return GestureDetector(
            onTap: () {
              setState(() {
                _selectedInstrumentIndex = index;
              });
            },
            child: Container(
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected
                    ? Theme.of(context).colorScheme.secondary
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected ? Colors.transparent : Colors.white24,
                ),
              ),
              child: Text(
                availableInstruments[index].name,
                style: TextStyle(
                  color: isSelected ? Colors.black : Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildStringsView() {
    final instrument = availableInstruments[_selectedInstrumentIndex];
    return Center(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: instrument.strings.map((stringNote) {
            final isCurrentNote = _note == stringNote && _cents.abs() <= 50;
            final isTuned = isCurrentNote && _cents.abs() <= 10;

            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AnimatedOpacity(
                    opacity: isTuned ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    child: const Icon(
                      Icons.check_circle,
                      color: Colors.greenAccent,
                      size: 32,
                    ),
                  ),
                  const SizedBox(height: 10),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOut,
                    width: 45,
                    height: isCurrentNote ? 160 : 130,
                    decoration: BoxDecoration(
                      color: isTuned
                          ? Colors.greenAccent.withValues(alpha: 0.2)
                          : (isCurrentNote ? Colors.white24 : Colors.white10),
                      borderRadius: BorderRadius.circular(25),
                      border: Border.all(
                        color: isTuned
                            ? Colors.greenAccent
                            : (isCurrentNote
                                  ? Theme.of(context).colorScheme.primary
                                  : Colors.transparent),
                        width: 2,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      stringNote,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: isTuned
                            ? Colors.greenAccent
                            : (isCurrentNote ? Colors.white : Colors.white54),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildMainTunerCircle() {
    // scale to make it fit slightly smaller
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      height: 150,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _buildCentIndicator('<', _cents < -10),
          Expanded(
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 130,
                  height: 130,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.05),
                    border: Border.all(
                      color: _getTuningColor().withValues(alpha: 0.5),
                      width: 2,
                    ),
                  ),
                ),
                Transform.rotate(
                  angle: (_cents.clamp(-50.0, 50.0) / 50.0) * (pi / 2),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Container(
                      margin: const EdgeInsets.only(top: 8, bottom: 120),
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _getTuningColor(),
                        boxShadow: [
                          BoxShadow(
                            color: _getTuningColor().withValues(alpha: 0.5),
                            blurRadius: 8,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _note,
                      style: Theme.of(context).textTheme.displayLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                        fontSize: 40,
                        color: _note == '-' ? Colors.white24 : Colors.white,
                      ),
                    ),
                    Text(
                      '${_pitch.toStringAsFixed(1)} Hz',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.white.withValues(alpha: 0.5),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          _buildCentIndicator('>', _cents > 10),
        ],
      ),
    );
  }

  Color _getTuningColor() {
    if (_note == '-') {
      return Colors.white24;
    }
    // Check if current note matches one of selected instrument strings
    final instrument = availableInstruments[_selectedInstrumentIndex];
    if (_cents.abs() <= 10 && instrument.strings.contains(_note)) {
      return Colors.greenAccent;
    }
    if (_cents.abs() <= 10) {
      return Colors.greenAccent;
    }
    if (_cents.abs() <= 25) {
      return Colors.orangeAccent;
    }
    return Colors.redAccent;
  }

  Widget _buildCentIndicator(String label, bool active) {
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: active
            ? _getTuningColor().withValues(alpha: 0.2)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: active ? _getTuningColor() : Colors.white24,
          width: 2,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: active ? _getTuningColor() : Colors.white24,
          fontWeight: FontWeight.bold,
          fontSize: 16,
        ),
      ),
    );
  }
}
