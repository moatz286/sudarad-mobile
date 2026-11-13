/// Built-in report templates, ported from the web app's
/// `lib/reportTemplates.ts`. The web prefills its single content box with
/// "Label: placeholder" lines; mobile has four separate fields, so a
/// standard template here supplies the per-section hint text instead.
class StandardReportTemplate {
  final String id;
  final String title;
  final String clinicalHint;
  final String findingsHint;
  final String impressionHint;
  final String recommendationHint;
  final String footer;

  const StandardReportTemplate({
    required this.id,
    required this.title,
    required this.clinicalHint,
    required this.findingsHint,
    required this.impressionHint,
    required this.recommendationHint,
    required this.footer,
  });

  factory StandardReportTemplate._base(
    String id,
    String title,
    String label,
    String footer,
  ) =>
      StandardReportTemplate(
        id: id,
        title: title,
        clinicalHint: 'Enter relevant clinical history for the $label study',
        findingsHint: 'Describe the $label findings in detail',
        impressionHint: 'Summarize the key diagnostic impression',
        recommendationHint: 'Add follow-up or management recommendations if needed',
        footer: footer,
      );
}

final Map<String, StandardReportTemplate> _byModality = {
  'CT': StandardReportTemplate._base('template-ct-default', 'CT General Report', 'CT',
      'Correlate with prior CT studies and clinical context where available.'),
  'MRI': StandardReportTemplate._base('template-mri-default', 'MRI General Report', 'MRI',
      'Recommend correlation with contrast sequences and prior MRI if clinically indicated.'),
  'XRAY': StandardReportTemplate._base('template-xray-default', 'X-Ray General Report', 'X-ray',
      'Comparison with prior radiographs is recommended when available.'),
  'US': StandardReportTemplate._base('template-us-default', 'Ultrasound General Report', 'ultrasound',
      'Clinical and laboratory correlation recommended.'),
  'MG': const StandardReportTemplate(
    id: 'template-mg-default',
    title: 'Mammography Report',
    clinicalHint: 'Enter indication, symptoms, prior breast imaging, and risk factors',
    findingsHint:
        'Describe breast density, masses, calcifications, asymmetries, and architectural distortion',
    impressionHint: 'Provide BI-RADS-aligned impression if applicable',
    recommendationHint: 'Recommend screening, diagnostic workup, or biopsy follow-up',
    footer: 'BI-RADS assessment and management recommendation should be documented when applicable.',
  ),
};

final StandardReportTemplate _generic = StandardReportTemplate._base(
  'template-generic-default',
  'General Imaging Report',
  'imaging',
  'Please correlate with clinical findings and prior imaging where relevant.',
);

/// The built-in template for a study's modality (case/whitespace
/// insensitive), falling back to the generic imaging template.
StandardReportTemplate standardReportTemplateFor(String? modality) =>
    _byModality[(modality ?? '').trim().toUpperCase()] ?? _generic;
