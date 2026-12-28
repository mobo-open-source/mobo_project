import 'package:flutter/material.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mobo_project/core/utils/color_constants.dart';
import '../provider/task_provider.dart';

/// Chatter ("Collaboration") section showing the messages of an Odoo record and a
/// box to post a new message or internal note. Messages are loaded and posted
/// through [TaskProvider].
class ChatterWidget extends StatefulWidget {
  /// Id of the record whose messages are shown.
  final int resId;
  /// Odoo model of the record, `project.task` by default.
  final String model;

  const ChatterWidget({super.key, required this.resId, this.model = 'project.task'});

  @override
  State<ChatterWidget> createState() => _ChatterWidgetState();
}

class _ChatterWidgetState extends State<ChatterWidget> {
  final _commentController = TextEditingController();
  bool _isInternal = false;
  List<Map<String, dynamic>> _messages = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadMessages();
  }

  Future<void> _loadMessages() async {
    final messages = await context.read<TaskProvider>().fetchMessages(widget.resId, model: widget.model);
    if (mounted) {
      setState(() {
        _messages = messages;
        _isLoading = false;
      });
    }
  }

  Future<void> _postMessage() async {
    if (_commentController.text.trim().isEmpty) return;

    final success = await context.read<TaskProvider>().postMessage(
      widget.resId,
      _commentController.text,
      isInternal: _isInternal,
      model: widget.model,
    );

    if (success) {
      _commentController.clear();
      _loadMessages();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Collaboration',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.grey.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.withValues(alpha: 0.1)),
          ),
          child: Column(
            children: [
              TextField(
                controller: _commentController,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: 'Type your message...',
                  border: InputBorder.none,
                ),
              ),
              Row(
                children: [
                   const Text('Internal Note'),
                  Switch(
                    value: _isInternal,
                    onChanged: (value) => setState(() => _isInternal = value),
                    activeColor: ColorConstants.primaryRed,
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const HugeIcon(icon: HugeIcons.strokeRoundedSent, color: ColorConstants.primaryRed, size: 24),
                    onPressed: _postMessage,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        if (_isLoading)
          const Center(child: CircularProgressIndicator())
        else if (_messages.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(child: Text('No messages yet', style: TextStyle(color: Colors.grey))),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _messages.length,
            separatorBuilder: (_, __) => const Divider(height: 24),
            itemBuilder: (context, index) {
              final msg = _messages[index];
              final author = msg['author_id'] is List ? msg['author_id'][1] : 'Unknown';
              final date = msg['date'] != null ? DateFormat('MMM dd, hh:mm a').format(DateTime.parse(msg['date'])) : '';

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(author, style: const TextStyle(fontWeight: FontWeight.bold)),
                      Text(date, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Html(data: msg['body'] ?? ''),
                ],
              );
            },
          ),
      ],
    );
  }
}
