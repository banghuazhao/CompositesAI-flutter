import 'package:domain/chat/entities/message.dart';

import 'chat_error.dart';

enum ChatResponseAttempt { initial, retry, regenerate }

/// The outcome of an attempt that didn't produce a complete new answer.
/// Keep transient failures out of the saved message text and model context.
/// A partial answer also carries its terminal status in persisted history.
class ChatResponseIssue {
  const ChatResponseIssue(this.target, {this.failure, this.restored = false});

  final Message target;
  final ChatFailure? failure;
  final bool restored;

  bool get stopped => failure == null;

  bool get inline => switch (failure?.type) {
        ChatErrorType.unauthorized ||
        ChatErrorType.forbidden ||
        ChatErrorType.notFound ||
        ChatErrorType.invalidRequest ||
        ChatErrorType.limitReached =>
          false,
        _ => true,
      };

  static ChatResponseIssue? fromHistory(Message message) {
    if (message.role != 'assistant' || message.quotaError != null) return null;
    for (final status in message.statusHistory.reversed) {
      if (status.hidden) continue;
      if (status.action == 'response_stopped') {
        return ChatResponseIssue(message);
      }
      if (status.action == 'response_interrupted') {
        return ChatResponseIssue(message, failure: ChatFailure.interrupted());
      }
    }
    return null;
  }
}
