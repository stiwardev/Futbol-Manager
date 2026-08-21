import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/fm_top_bar.dart';
import '../../core/utils/responsive.dart';
import '../../data/data_manager.dart';

/// Pantalla de gestión de entrenamiento semanal
class TrainingScheduleScreen extends StatefulWidget {
  const TrainingScheduleScreen({super.key});

  @override
  State<TrainingScheduleScreen> createState() => _TrainingScheduleScreenState();
}

class _TrainingScheduleScreenState extends State<TrainingScheduleScreen> {
  String _teamId = '';
  int _currentGameweek = 1;
  String _selectedFocus =
      'balanced'; // 'attack', 'defense', 'physical', 'technique', 'rest', 'balanced'
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final dataManager = DataManagerProvider.of(context);
    final gameState = await dataManager.gameStateRepository.getGameState();
    if (!mounted) return;

    setState(() {
      _teamId = gameState?.teamId ?? '';
      _currentGameweek = gameState?.currentGameweek ?? 1;
    });

    try {
      // Cargar entrenamiento guardado si existe
      final training = await dataManager.trainingWeekRepository.getTrainingWeek(
        _teamId,
        _currentGameweek,
      );
      if (training != null && mounted) {
        setState(() {
          _selectedFocus = training.trainingFocus ?? 'balanced';
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Error cargando entrenamiento: $e'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _saveTrainingPlan() async {
    if (_saving) return;

    if (_teamId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('❌ No hay equipo seleccionado'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _saving = true);

    try {
      final dataManager = DataManagerProvider.of(context);

      await dataManager.trainingWeekRepository.saveTrainingWeek(
        teamId: _teamId,
        gameweek: _currentGameweek,
        trainingFocus: _selectedFocus,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('✅ Plan de entrenamiento guardado'),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
        ),
      );

      // Volver atrás
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('❌ Error: $e'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bg = AppColors.background(context);
    final surf = AppColors.surface(context);
    final textP = AppColors.textP(context);
    final textS = AppColors.textS(context);
    final border = AppColors.div(context);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: [
            FmTopBar(
              title: 'ENTRENAMIENTO SEMANAL',
              onBack: () => Navigator.pop(context),
            ),
            if (_loading)
              const Expanded(child: Center(child: CircularProgressIndicator()))
            else
              Expanded(
                child: ListView(
                  padding: EdgeInsets.all(Responsive.of(context).screenPadding),
                  children: [
                    _buildWeekInfo(textP, textS, surf, border),
                    SizedBox(height: Responsive.of(context).s(16)),
                    _buildFocusSelector(textP, textS, surf, border),
                    SizedBox(height: Responsive.of(context).s(16)),
                    _buildImpactPreview(textP, textS, surf, border),
                    SizedBox(height: Responsive.of(context).s(16)),
                    _buildSaveButton(textP),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildWeekInfo(Color textP, Color textS, Color surf, Color border) {
    final r = Responsive.of(context);
    return Container(
      padding: EdgeInsets.all(r.s(16)),
      decoration: BoxDecoration(
        color: surf,
        borderRadius: BorderRadius.circular(r.cardRadius),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.calendar_today,
                size: r.icon(20),
                color: AppColors.primary,
              ),
              SizedBox(width: r.s(8)),
              Text(
                'Jornada $_currentGameweek',
                style: TextStyle(
                  fontSize: r.sp(17),
                  fontWeight: FontWeight.bold,
                  color: textP,
                ),
              ),
            ],
          ),
          SizedBox(height: r.s(8)),
          Text(
            'Selecciona el enfoque de entrenamiento para esta semana. '
            'Los jugadores mejorarán sus atributos según el tipo elegido.',
            style: TextStyle(fontSize: r.sp(13), color: textS),
          ),
        ],
      ),
    );
  }

  Widget _buildFocusSelector(
    Color textP,
    Color textS,
    Color surf,
    Color border,
  ) {
    final r = Responsive.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Tipo de Entrenamiento',
          style: TextStyle(
            fontSize: r.sp(16),
            fontWeight: FontWeight.bold,
            color: textP,
          ),
        ),
        SizedBox(height: r.s(10)),
        _buildFocusOption(
          'attack',
          'Ataque',
          'Mejora técnica y velocidad',
          const Color(0xFFDC2626),
          textP,
          textS,
          surf,
          border,
        ),
        SizedBox(height: Responsive.of(context).s(8)),
        _buildFocusOption(
          'defense',
          'Defensa',
          'Mejora físico y táctica defensiva',
          const Color(0xFF2563EB),
          textP,
          textS,
          surf,
          border,
        ),
        SizedBox(height: Responsive.of(context).s(8)),
        _buildFocusOption(
          'physical',
          'Físico',
          'Mejora resistencia y fuerza',
          const Color(0xFFF59E0B),
          textP,
          textS,
          surf,
          border,
        ),
        SizedBox(height: Responsive.of(context).s(8)),
        _buildFocusOption(
          'technique',
          'Técnica',
          'Mejora habilidades técnicas',
          const Color(0xFF8B5CF6),
          textP,
          textS,
          surf,
          border,
        ),
        SizedBox(height: Responsive.of(context).s(8)),
        _buildFocusOption(
          'rest',
          'Descanso',
          'Recupera forma y previene lesiones',
          const Color(0xFF10B981),
          textP,
          textS,
          surf,
          border,
        ),
        SizedBox(height: Responsive.of(context).s(8)),
        _buildFocusOption(
          'balanced',
          'Equilibrado',
          'Mejora general sin especializarse',
          const Color(0xFF6B7280),
          textP,
          textS,
          surf,
          border,
        ),
      ],
    );
  }

  Widget _buildFocusOption(
    String value,
    String title,
    String description,
    Color color,
    Color textP,
    Color textS,
    Color surf,
    Color border,
  ) {
    final isSelected = _selectedFocus == value;
    final r = Responsive.of(context);

    return GestureDetector(
      onTap: () => setState(() => _selectedFocus = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.all(r.s(14)),
        decoration: BoxDecoration(
          color: isSelected ? color.withValues(alpha: 0.1) : surf,
          borderRadius: BorderRadius.circular(r.cardRadius),
          border: Border.all(
            color: isSelected ? color : border,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: r.s(20),
              height: r.s(20),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? color : border,
                  width: 2,
                ),
                color: isSelected ? color : Colors.transparent,
              ),
              child: isSelected
                  ? Icon(Icons.check, size: r.icon(13), color: Colors.white)
                  : null,
            ),
            SizedBox(width: r.s(12)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: r.sp(15),
                      fontWeight: FontWeight.bold,
                      color: isSelected ? color : textP,
                    ),
                  ),
                  Text(
                    description,
                    style: TextStyle(fontSize: r.sp(12), color: textS),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImpactPreview(
    Color textP,
    Color textS,
    Color surf,
    Color border,
  ) {
    final impacts = _getImpactForFocus(_selectedFocus);
    final r = Responsive.of(context);

    return Container(
      padding: EdgeInsets.all(r.s(16)),
      decoration: BoxDecoration(
        color: surf,
        borderRadius: BorderRadius.circular(r.cardRadius),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.trending_up,
                size: r.icon(20),
                color: AppColors.primary,
              ),
              SizedBox(width: r.s(8)),
              Text(
                'Impacto Esperado',
                style: TextStyle(
                  fontSize: r.sp(16),
                  fontWeight: FontWeight.bold,
                  color: textP,
                ),
              ),
            ],
          ),
          SizedBox(height: r.s(12)),
          ...impacts.map(
            (impact) => Padding(
              padding: EdgeInsets.only(bottom: r.s(8)),
              child: Row(
                children: [
                  Icon(
                    impact['icon'] as IconData,
                    size: r.icon(18),
                    color: impact['color'] as Color,
                  ),
                  SizedBox(width: r.s(8)),
                  Text(
                    impact['label'] as String,
                    style: TextStyle(fontSize: r.sp(13), color: textP),
                  ),
                  const Spacer(),
                  Text(
                    impact['value'] as String,
                    style: TextStyle(
                      fontSize: r.sp(13),
                      fontWeight: FontWeight.bold,
                      color: impact['color'] as Color,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 16),
          Text(
            '💡 Consejo: Alterna tipos de entrenamiento para desarrollo equilibrado',
            style: TextStyle(
              fontSize: r.sp(12),
              color: textS,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }

  List<Map<String, dynamic>> _getImpactForFocus(String focus) {
    switch (focus) {
      case 'attack':
        return [
          {
            'icon': Icons.flash_on,
            'label': 'Velocidad',
            'value': '+1-2',
            'color': const Color(0xFFF59E0B),
          },
          {
            'icon': Icons.star,
            'label': 'Técnica',
            'value': '+1-2',
            'color': const Color(0xFF8B5CF6),
          },
          {
            'icon': Icons.favorite,
            'label': 'Forma',
            'value': '+0.3',
            'color': const Color(0xFFDC2626),
          },
        ];
      case 'defense':
        return [
          {
            'icon': Icons.fitness_center,
            'label': 'Físico',
            'value': '+1-2',
            'color': const Color(0xFF2563EB),
          },
          {
            'icon': Icons.star,
            'label': 'Técnica',
            'value': '+0-1',
            'color': const Color(0xFF8B5CF6),
          },
          {
            'icon': Icons.favorite,
            'label': 'Forma',
            'value': '+0.2',
            'color': const Color(0xFFDC2626),
          },
        ];
      case 'physical':
        return [
          {
            'icon': Icons.fitness_center,
            'label': 'Físico',
            'value': '+1-3',
            'color': const Color(0xFF2563EB),
          },
          {
            'icon': Icons.flash_on,
            'label': 'Velocidad',
            'value': '+0-1',
            'color': const Color(0xFFF59E0B),
          },
          {
            'icon': Icons.favorite,
            'label': 'Forma',
            'value': '+0.1',
            'color': const Color(0xFFDC2626),
          },
        ];
      case 'technique':
        return [
          {
            'icon': Icons.star,
            'label': 'Técnica',
            'value': '+1-3',
            'color': const Color(0xFF8B5CF6),
          },
          {
            'icon': Icons.favorite,
            'label': 'Forma',
            'value': '+0.3',
            'color': const Color(0xFFDC2626),
          },
        ];
      case 'rest':
        return [
          {
            'icon': Icons.favorite,
            'label': 'Forma',
            'value': '+1.5',
            'color': const Color(0xFF10B981),
          },
          {
            'icon': Icons.healing,
            'label': 'Recuperación',
            'value': 'Mejor',
            'color': const Color(0xFF10B981),
          },
          {
            'icon': Icons.warning,
            'label': 'Prevención lesiones',
            'value': 'Alta',
            'color': const Color(0xFF10B981),
          },
        ];
      default: // balanced
        return [
          {
            'icon': Icons.flash_on,
            'label': 'Velocidad',
            'value': '+0-1',
            'color': const Color(0xFFF59E0B),
          },
          {
            'icon': Icons.star,
            'label': 'Técnica',
            'value': '+0-1',
            'color': const Color(0xFF8B5CF6),
          },
          {
            'icon': Icons.fitness_center,
            'label': 'Físico',
            'value': '+0-1',
            'color': const Color(0xFF2563EB),
          },
          {
            'icon': Icons.favorite,
            'label': 'Forma',
            'value': '+0.2',
            'color': const Color(0xFFDC2626),
          },
        ];
    }
  }

  Widget _buildSaveButton(Color textP) {
    return ElevatedButton(
      onPressed: _saving ? null : _saveTrainingPlan,
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primary,
        padding: const EdgeInsets.symmetric(vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: _saving
          ? const SizedBox(
              height: 20,
              width: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
              ),
            )
          : const Text(
              'GUARDAR PLAN DE ENTRENAMIENTO',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
    );
  }
}
