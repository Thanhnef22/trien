import 'package:flutter/material.dart';

import '../app/theme.dart';

/// Hiện dữ liệu từ [source]; đọc lỗi thì báo và cho thử lại.
class Loaded<T extends Object> extends StatefulWidget {
  const Loaded({
    required this.source,
    required this.builder,
    this.failure = 'Không đọc được dữ liệu',
    this.waiting = const SizedBox.shrink(),
    super.key,
  });

  final Stream<T> Function() source;
  final Widget Function(BuildContext context, T data) builder;
  final String failure;

  /// Hiện trong lúc chờ. Đọc trên máy rất nhanh nên mặc định để trống.
  final Widget waiting;

  @override
  State<Loaded<T>> createState() => _LoadedState<T>();
}

class _LoadedState<T extends Object> extends State<Loaded<T>> {
  late Stream<T> _stream = widget.source();

  @override
  Widget build(BuildContext context) => StreamBuilder<T>(
    stream: _stream,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        final colors = TrienColors.of(context);
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.failure,
                style: TrienText.body.copyWith(color: colors.ink),
              ),
              TextButton(
                onPressed: () => setState(() => _stream = widget.source()),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                child: const Text('Thử lại'),
              ),
            ],
          ),
        );
      }
      return switch (snapshot.data) {
        final data? => widget.builder(context, data),
        null => widget.waiting,
      };
    },
  );
}
