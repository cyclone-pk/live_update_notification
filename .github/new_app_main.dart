import 'package:flutter/material.dart';
import 'package:live_update_notification/live_update_notification.dart';

void main() => runApp(const MaterialApp(home: Home()));

class Home extends StatelessWidget {
  const Home({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: FilledButton(
        onPressed: () async {
          if (!await LiveUpdates.requestPermission()) return;
          await LiveUpdates.startOrUpdate(
            'order-1234',
            const LiveUpdateContent(
              title: 'Order #1234',
              body: 'On the way',
              progress: 0.6,
              android: AndroidLiveUpdateOptions(shortCriticalText: '10 min'),
            ),
          );
          debugPrint('${await LiveUpdates.diagnose()}');
        },
        child: const Text('Track order'),
      ),
    ),
  );
}
