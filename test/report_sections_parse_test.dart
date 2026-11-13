import 'package:flutter_test/flutter_test.dart';
import 'package:sudarad_mobile/core/constants/standard_report_templates.dart';
import 'package:sudarad_mobile/core/models/report.dart';

void main() {
  group('ReportSections.parse', () {
    test('round-trips the layout produced by toContent', () {
      const original = ReportSections(
        clinicalInformation: 'Cough for 2 weeks',
        findings: 'Right lower lobe opacity',
        recommendation: 'Follow-up CT',
      );
      final parsed = ReportSections.parse(original.toContent(), impression: 'Pneumonia');
      expect(parsed.clinicalInformation, 'Cough for 2 weeks');
      expect(parsed.findings, 'Right lower lobe opacity');
      expect(parsed.recommendation, 'Follow-up CT');
      expect(parsed.impression, 'Pneumonia');
    });

    test('reads web-style inline headings', () {
      final parsed = ReportSections.parse(
        'Clinical Information: fever\n\nFindings: consolidation\n\nImpression: pneumonia',
      );
      expect(parsed.clinicalInformation, 'fever');
      expect(parsed.findings, 'consolidation');
      expect(parsed.impression, 'pneumonia');
    });

    test('text without headings becomes findings', () {
      final parsed = ReportSections.parse('Normal study.');
      expect(parsed.findings, 'Normal study.');
      expect(parsed.clinicalInformation, isEmpty);
    });
  });

  test('standard template falls back to the generic one', () {
    expect(standardReportTemplateFor('ct').title, 'CT General Report');
    expect(standardReportTemplateFor(' MG ').title, 'Mammography Report');
    expect(standardReportTemplateFor('FLUOROSCOPY').title, 'General Imaging Report');
    expect(standardReportTemplateFor(null).title, 'General Imaging Report');
  });
}
