/// Encuesta diaria de hábitos y estrés para el motor (RF-20).
///
/// Mismas columnas y límites que `public.encuestas_diarias`: horas del DÍA
/// (0 a 24, y sueño + trabajo + ejercicio ≤ 24) y estrés de 1 a 10.
class EncuestaDiaria {
  const EncuestaDiaria({
    required this.id,
    required this.fecha,
    this.hrSueno = 7,
    this.hrTrabajo = 8,
    this.hrPantalla = 4,
    this.hrActFis = 0.5,
    this.estresLaboral = 5,
    this.estresAcademico = 5,
    this.estresFinanc = 5,
    this.interaccionSocial = true,
    this.autocuidado = true,
  });

  final String id;
  final String fecha;
  final double hrSueno;
  final double hrTrabajo;
  final double hrPantalla;
  final double hrActFis;
  final int estresLaboral;
  final int estresAcademico;
  final int estresFinanc;
  final bool interaccionSocial;
  final bool autocuidado;

  /// CHECK `encuestas_diarias_horas_del_dia`.
  double get horasOcupadas => hrSueno + hrTrabajo + hrActFis;
  bool get horasValidas => horasOcupadas <= 24;

  EncuestaDiaria copyWith({
    double? hrSueno,
    double? hrTrabajo,
    double? hrPantalla,
    double? hrActFis,
    int? estresLaboral,
    int? estresAcademico,
    int? estresFinanc,
    bool? interaccionSocial,
    bool? autocuidado,
  }) => EncuestaDiaria(
    id: id,
    fecha: fecha,
    hrSueno: hrSueno ?? this.hrSueno,
    hrTrabajo: hrTrabajo ?? this.hrTrabajo,
    hrPantalla: hrPantalla ?? this.hrPantalla,
    hrActFis: hrActFis ?? this.hrActFis,
    estresLaboral: estresLaboral ?? this.estresLaboral,
    estresAcademico: estresAcademico ?? this.estresAcademico,
    estresFinanc: estresFinanc ?? this.estresFinanc,
    interaccionSocial: interaccionSocial ?? this.interaccionSocial,
    autocuidado: autocuidado ?? this.autocuidado,
  );

  Map<String, dynamic> parametrosRpc() => {
    'p_id': id,
    'p_fecha': fecha,
    'p_hr_sueno': hrSueno,
    'p_hr_trabajo': hrTrabajo,
    'p_hr_pantalla': hrPantalla,
    'p_hr_act_fis': hrActFis,
    'p_estres_laboral': estresLaboral,
    'p_estres_academico': estresAcademico,
    'p_estres_financ': estresFinanc,
    'p_interaccion_social': interaccionSocial,
    'p_autocuidado': autocuidado,
    'p_canal': 'formulario',
  };

  factory EncuestaDiaria.desdeJson(Map<String, dynamic> j) {
    double n(String k) => (j[k] as num).toDouble();
    int e(String k) => (j[k] as num).toInt();
    return EncuestaDiaria(
      id: j['id'] as String,
      fecha: j['fecha'] as String,
      hrSueno: n('hr_sueno'),
      hrTrabajo: n('hr_trabajo'),
      hrPantalla: n('hr_pantalla'),
      hrActFis: n('hr_act_fis'),
      estresLaboral: e('estres_laboral'),
      estresAcademico: e('estres_academico'),
      estresFinanc: e('estres_financ'),
      interaccionSocial: j['interaccion_social'] as bool,
      autocuidado: j['autocuidado'] as bool,
    );
  }
}
