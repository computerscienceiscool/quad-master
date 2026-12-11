import 'package:flutter/material.dart';

import 'focusable_tap_target.dart';

class AddTaskField extends StatefulWidget {
  final Function(String) onAdd;
  final VoidCallback? onTemplateTap;

  const AddTaskField({
    super.key,
    required this.onAdd,
    this.onTemplateTap,
  });

  @override
  State<AddTaskField> createState() => _AddTaskFieldState();
}

class _AddTaskFieldState extends State<AddTaskField> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  final _barFocusNode = FocusNode(debugLabel: 'add new');
  bool _isExpanded = false;

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    _barFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Escape cancels the open bar, like the close button. A click anywhere
    // on the collapsed bar opens it, not only on the "+" box and label.
    return Actions(
      actions: _isExpanded
          ? <Type, Action<Intent>>{
              DismissIntent: CallbackAction<DismissIntent>(
                onInvoke: (_) {
                  _cancelFromKeyboard();
                  return null;
                },
              ),
            }
          : const <Type, Action<Intent>>{},
      child: MouseRegion(
        cursor: _isExpanded ? MouseCursor.defer : SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: _isExpanded ? null : _expand,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.grey[100],
              border: Border(
                top: BorderSide(color: Colors.grey[300]!),
              ),
            ),
            child: _isExpanded ? _buildExpanded() : _buildCollapsed(),
          ),
        ),
      ),
    );
  }

  Widget _buildExpanded() {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _controller,
            focusNode: _focusNode,
            decoration: const InputDecoration(
              hintText: 'Enter task name...',
              border: InputBorder.none,
              contentPadding: EdgeInsets.zero,
            ),
            textCapitalization: TextCapitalization.sentences,
            onSubmitted: _submitTask,
          ),
        ),
        if (widget.onTemplateTap != null)
          IconButton(
            icon: const Icon(Icons.library_books, size: 20),
            onPressed: () {
              _collapse();
              widget.onTemplateTap!();
            },
            tooltip: 'Templates',
          ),
        IconButton(
          icon: const Icon(Icons.close),
          onPressed: _collapse,
          tooltip: 'Cancel',
        ),
        IconButton(
          icon: const Icon(Icons.check),
          onPressed: () => _submitTask(_controller.text),
          tooltip: 'Add',
        ),
      ],
    );
  }

  Widget _buildCollapsed() {
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        children: [
          // Tab stop for the bar: Enter or Space opens it.
          Expanded(
            child: FocusableTapTarget(
              onTap: _expand,
              focusNode: _barFocusNode,
              semanticLabel: 'Add new task',
              focusDecoration: BoxDecoration(
                border: Border.all(color: Colors.grey[600]!, width: 2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey[400]!),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Icon(
                      Icons.add,
                      color: Colors.grey[600],
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'add new',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.grey[600],
                        fontSize: 16,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Stays at the right edge and gives up to half the bar at large
          // text sizes, where its label shortens instead of overflowing.
          if (widget.onTemplateTap != null)
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth / 2),
              child: GestureDetector(
                onTap: widget.onTemplateTap,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.blue.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.blue.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.library_books,
                        size: 16,
                        color: Colors.blue[700],
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          'templates',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.blue[700],
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _expand() {
    setState(() => _isExpanded = true);
    _focusNode.requestFocus();
  }

  void _collapse() {
    setState(() => _isExpanded = false);
    _controller.clear();
    _focusNode.unfocus();
  }

  /// Collapses on Escape and leaves keyboard focus on the bar, so Enter
  /// opens it again.
  void _cancelFromKeyboard() {
    _collapse();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_isExpanded) _barFocusNode.requestFocus();
    });
  }

  void _submitTask(String value) {
    final name = value.trim();
    if (name.isNotEmpty) {
      widget.onAdd(name);
      _controller.clear();
      // Keep expanded for adding more tasks
      _focusNode.requestFocus();
    }
  }
}
