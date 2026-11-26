import 'dart:convert';

import 'package:domain/chat/entities/chat_quota.dart';
import 'package:domain/common/domain_exceptions.dart';
import 'package:http/http.dart';

/// Helper function to map server errors to domain-specific exceptions
DomainException mapServerErrorToDomainException(Response response) {
  final statusCode = response.statusCode;
  String? message;
  try {
    final responseData = jsonDecode(response.body);
    // FastAPI uses 'detail'; fall back to 'message' for other backends.
    final detail = responseData['detail'] ?? responseData['message'];
    if (statusCode == 429) {
      final quota = ChatQuotaException.fromPayload(detail);
      if (quota != null) return quota;
    }
    message = detail?.toString();
  } catch (e) {
    // 不是JSON，用原始body或null
    message = null;
  }


  switch (statusCode) {
    case 400:
      return BadRequestException(message ?? 'Bad Request');
    case 401:
      return UnauthorizedException(message ?? 'Unauthorized. Access Token is expired or invalid.');
    case 403:
      return ForbiddenException(message ?? 'Forbidden');
    case 404:
      return NotFoundException(message ?? 'Not Found');
    case 409:
      return ResourceAlreadyExistsException(message ?? 'Resource already exists');
    case 422:
      return UnprocessableEntityException(message ?? 'Unprocessable Entity');
    case 429:
      return TooManyRequestsException(message ?? 'Too Many Requests');
    case 500:
      return InternalServerErrorException(message ?? 'Internal Server Error');
    default:
      return InternalServerErrorException(message ?? 'Server error with status code $statusCode');
  }
}
