// win-56: what runs in the separate export process (see ExportProcess).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../core/model/project.dart';
import '../platform/win_window.dart';
import '../remote/remote_export.dart';
import '../remote/remote_jobs.dart';
import '../services/app_log.dart';
import '../services/export_process.dart';
import '../services/export_resume.dart';
import 'export_screen.dart';
import 'theme.dart';

class ExportApp extends StatefulWidget {
  final Directory dir;
  const ExportApp({super.key, required this.dir});

  @override
  State<ExportApp> createState() => _ExportAppState();
}

class _ExportAppState extends State<ExportApp> {
  final job = RemoteJobs().start('export');
  Project? _project;
  RemoteExport? _export;

  @override
  void initState() {
    super.initState();
    WinWindow.outOfSight();
    WidgetsBinding.instance.addPostFrameCallback((_) => WinWindow.outOfSight());
    unawaited(_go());
  }

  Future<void> _go() async {
    try {
      final note = ExportNote.parse(await ExportProcess.noteFile(widget.dir).readAsString())!;
      final p = Project.fromJson(jsonDecode(await ExportProcess.projectFile(widget.dir).readAsString()) as Map<String, dynamic>);
      if (!mounted) return;
      setState(() {
        _project = p;
        _export = RemoteExport(
            job: job, shortSide: note.shortSide, fps: note.fps, folder: note.folder, fileName: note.fileName, high: note.high,
            from: note.from, to: note.to, encoder: note.encoder, restarts: note.tries, child: true);
      });
    } catch (e) {
      job.fail('$e');
    }
    while (job.running) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (ExportProcess.cancelFile(widget.dir).existsSync()) job.onCancel?.call();
      await ExportProcess.report(widget.dir, job.toJson());
      // The editor was closed: its folder is gone or nobody reads the status; the video is still finished.
    }
    await ExportProcess.report(widget.dir, job.toJson());
    AppLog.info('export', 'Export process ends: ${job.state}');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    exit(0);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: MA.theme(),
        home: _export == null ? const SizedBox.shrink() : ExportScreen(project: _project!, remote: _export),
      );
}
