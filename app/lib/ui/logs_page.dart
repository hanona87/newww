import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../data/gallery_repository.dart';
import '../models/gallery_entry.dart';
import 'app_theme.dart';

class LogsPage extends StatefulWidget {
  const LogsPage({
    required this.repository,
    required this.languageCode,
    super.key,
  });

  final GalleryRepository repository;
  final String languageCode;

  @override
  State<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends State<LogsPage> {
  String? _eventType;
  late Future<List<EventLogRecord>> _events;
  late Future<List<TestRunRecord>> _runs;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _events = widget.repository.listEvents(eventType: _eventType);
    _runs = widget.repository.listTestRuns();
  }

  Future<void> _export() async {
    final events = await _events;
    final runs = await _runs;
    final csv = StringBuffer(
      'record_type,timestamp,event,source,label,score,correct,total,accuracy\n',
    );
    for (final event in events) {
      csv.writeln(
        'event,${event.timestamp.toUtc().toIso8601String()},'
        '${_escape(event.eventType)},${_escape(event.source)},'
        '${_escape(event.label ?? '')},${event.score ?? ''},,,',
      );
    }
    for (final run in runs) {
      csv.writeln(
        'test_run,${run.completedAt.toUtc().toIso8601String()},'
        'accuracy,,,,${run.correct},${run.total},'
        '${(run.accuracy * 100).toStringAsFixed(1)}%',
      );
    }
    await SharePlus.instance.share(
      ShareParams(
        subject: 'VisionAssist privacy-safe test report',
        text: csv.toString(),
      ),
    );
  }

  String _escape(String value) => '"${value.replaceAll('"', '""')}"';

  @override
  Widget build(BuildContext context) {
    final arabic = widget.languageCode == 'ar';
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: arabic ? 'تصدير' : 'Export privacy-safe report',
            onPressed: _export,
            icon: const Icon(Icons.ios_share),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: AppHeroHeader(
              title: arabic ? 'السجلات' : 'Logs',
              subtitle: arabic
                  ? 'سجل محلي للأحداث ونتائج الاختبار — دون صور أو أسماء.'
                  : 'Local event and test-run history — no images or names.',
              icon: Icons.receipt_long_rounded,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: DropdownButtonFormField<String?>(
              initialValue: _eventType,
              decoration: InputDecoration(
                labelText: arabic ? 'تصفية الأحداث' : 'Filter events',
              ),
              items: [
                DropdownMenuItem<String?>(
                  value: null,
                  child: Text(arabic ? 'كل الأحداث' : 'All events'),
                ),
                for (final category in EventCategory.values)
                  DropdownMenuItem(
                    value: category.wireValue,
                    child: Text(category.wireValue),
                  ),
                const DropdownMenuItem(
                  value: 'test_run',
                  child: Text('test_run'),
                ),
              ],
              onChanged: (value) => setState(() {
                _eventType = value;
                _reload();
              }),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<EventLogRecord>>(
              future: _events,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text('Log read failed: ${snapshot.error}'),
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final events = snapshot.data!;
                if (events.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: const BoxDecoration(
                              color: AppColors.lavenderCard,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.event_note,
                              size: 38,
                              color: AppColors.violet,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            arabic
                                ? 'لا توجد أحداث محفوظة.'
                                : 'No events recorded.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                  itemCount: events.length,
                  itemBuilder: (context, index) {
                    final event = events[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          leading: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.lavenderCard,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.event_note,
                              color: AppColors.violet,
                              size: 20,
                            ),
                          ),
                          title: Text(
                            event.eventType,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.textDark,
                            ),
                          ),
                          subtitle: Text(
                            '${event.timestamp.toLocal()} · ${event.source}'
                            '${event.label == null ? '' : ' · ${event.label}'}'
                            '${event.status == null ? '' : ' · ${event.status}'}'
                            '${event.distanceCm == null ? '' : ' · ${event.distanceCm!.toStringAsFixed(0)} cm'}',
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12.5,
                            ),
                          ),
                          trailing: event.score == null
                              ? null
                              : Text(
                                  event.score!.toStringAsFixed(2),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.violet,
                                  ),
                                ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          FutureBuilder<List<TestRunRecord>>(
            future: _runs,
            builder: (context, snapshot) {
              if (!snapshot.hasData || snapshot.data!.isEmpty) {
                return const SizedBox.shrink();
              }
              final run = snapshot.data!.first;
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                child: AppSectionCard(
                  padding: const EdgeInsets.all(14),
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.assessment_outlined),
                    title: Text(
                      arabic ? 'آخر اختبار' : 'Latest test run',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.textDark,
                      ),
                    ),
                    subtitle: Text(
                      '${run.correct}/${run.total} · ${(run.accuracy * 100).toStringAsFixed(1)}%',
                      style: const TextStyle(color: AppColors.textMuted),
                    ),
                  ),
                ),
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              arabic
                  ? 'لا تتضمن السجلات صورًا أو قصاصات وجوه أو تضمينات أو أسماء أفراد.'
                  : 'Logs exclude images, face crops, embeddings and enrolled names.',
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
