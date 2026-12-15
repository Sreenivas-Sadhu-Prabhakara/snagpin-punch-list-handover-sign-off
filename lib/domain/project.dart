/// The few settings that are not part of the append-only register: who the
/// job is for, and the defect-liability terms the operator has read off their
/// own contract.
///
/// They sit outside the register because they are corrections of fact about
/// the job, not events. They cannot be used to quietly rewrite a signed
/// handover: a sign-off record stores a digest of the report as it stood when
/// it was signed, plus its own copy of the liability terms, so changing any of
/// this afterwards is visible.
library;

import 'dates.dart';


/// The defect-liability period.
///
/// **This app ships no default and will never suggest one.** Defect-liability
/// periods are a term of the contract between the parties. They are not set by
/// statute in either India or the Philippines, they differ between a villa fit-
/// out and a tower, and a number invented by software would be read as a norm.
/// The operator types what their contract says, names the clause, and ticks
/// that they checked it. Until they do, every report this app produces is
/// stamped DRAFT and no sign-off can be recorded.
class DefectLiability {
  const DefectLiability({
    this.months,
    this.startsOn,
    this.contractReference = '',
    this.confirmedAgainstContract = false,
  });

  /// Whole months, as written in the contract. Null means not entered.
  final int? months;

  /// The date the period runs from, as the contract defines it. The operator
  /// chooses it; this app does not assume it is the handover date.
  final DateTime? startsOn;

  /// Where in the contract it says so. Free text: "Clause 14.3", "Annexure B".
  final String contractReference;

  /// The operator has confirmed these figures against the contract itself.
  final bool confirmedAgainstContract;

  /// The label shown on every field of this block.
  static const String label = 'Check your contract';

  static const String explanation =
      'The defect-liability period, and the date it starts from, come from the '
      'contract for this job. They are not fixed by law in India or the '
      'Philippines, and they vary from job to job, so SnagPin has no default '
      'and will not suggest one. Type what your contract says and name the '
      'clause. Until these are confirmed, every report is stamped DRAFT and '
      'sign-off is refused.';

  bool get isStated => months != null && confirmedAgainstContract;

  /// Where the entered period would end. Shown only as arithmetic on the
  /// operator's own figures, never as advice.
  DateTime? get endsOn {
    final from = startsOn;
    final count = months;
    if (from == null || count == null) return null;
    return addMonths(from, count);
  }

  /// The sentence the closure report prints.
  String get reportLine {
    if (!isStated) {
      return 'Defect-liability period: NOT CONFIRMED. The operator has not '
          'entered and confirmed a period from the contract, so this report '
          'states none. Read the contract for this job.';
    }
    final from = startsOn;
    final until = endsOn;
    final clause = contractReference.isEmpty
        ? 'no clause reference was entered'
        : 'per $contractReference';
    if (from == null || until == null) {
      return 'Defect-liability period: $months months ($clause). The start '
          'date has not been entered, so the end date is not stated here.';
    }
    return 'Defect-liability period: $months months from '
        '${readableDate(from)}, ending ${readableDate(until)} ($clause), as '
        'entered and confirmed by the operator against the contract.';
  }

  DefectLiability copyWith({
    int? months,
    bool clearMonths = false,
    DateTime? startsOn,
    bool clearStartsOn = false,
    String? contractReference,
    bool? confirmedAgainstContract,
  }) => DefectLiability(
    months: clearMonths ? null : (months ?? this.months),
    startsOn: clearStartsOn ? null : (startsOn ?? this.startsOn),
    contractReference: contractReference ?? this.contractReference,
    confirmedAgainstContract:
        confirmedAgainstContract ?? this.confirmedAgainstContract,
  );

  Map<String, Object?> toJson() => {
    if (months != null) 'months': months,
    if (startsOn != null) 'startsOn': ymd(startsOn!),
    'contractReference': contractReference,
    'confirmedAgainstContract': confirmedAgainstContract,
  };

  static DefectLiability fromJson(Object? json) {
    if (json is! Map) return const DefectLiability();
    final months = json['months'];
    return DefectLiability(
      months: months is int ? months : null,
      startsOn: parseYmd(json['startsOn']),
      contractReference: json['contractReference'] is String
          ? json['contractReference'] as String
          : '',
      confirmedAgainstContract: json['confirmedAgainstContract'] == true,
    );
  }
}

/// Who the job is for and who is handing it over.
class ProjectSettings {
  const ProjectSettings({
    this.projectName = '',
    this.contractorName = '',
    this.clientName = '',
    this.defaultInspector = '',
    this.defectLiability = const DefectLiability(),
  });

  final String projectName;
  final String contractorName;

  /// Shown on the closure report. Never used in a filename: see the README on
  /// what is stored and where.
  final String clientName;

  /// Pre-fills the inspector field. The person recording still confirms it.
  final String defaultInspector;

  final DefectLiability defectLiability;

  ProjectSettings copyWith({
    String? projectName,
    String? contractorName,
    String? clientName,
    String? defaultInspector,
    DefectLiability? defectLiability,
  }) => ProjectSettings(
    projectName: projectName ?? this.projectName,
    contractorName: contractorName ?? this.contractorName,
    clientName: clientName ?? this.clientName,
    defaultInspector: defaultInspector ?? this.defaultInspector,
    defectLiability: defectLiability ?? this.defectLiability,
  );

  Map<String, Object?> toJson() => {
    'projectName': projectName,
    'contractorName': contractorName,
    'clientName': clientName,
    'defaultInspector': defaultInspector,
    'defectLiability': defectLiability.toJson(),
  };

  static ProjectSettings fromJson(Object? json) {
    if (json is! Map) return const ProjectSettings();
    String text(String key) => json[key] is String ? json[key] as String : '';
    return ProjectSettings(
      projectName: text('projectName'),
      contractorName: text('contractorName'),
      clientName: text('clientName'),
      defaultInspector: text('defaultInspector'),
      defectLiability: DefectLiability.fromJson(json['defectLiability']),
    );
  }
}
