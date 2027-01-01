import '../../../../core/utilities/app_date.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../entities/event_models.dart';

abstract class EventRepository {
  Future<List<EventDefinition>> listEventDefinitions({String? type});

  Future<EventDefinition> createEventDefinition({
    required String type,
    required AppDate startDate,
    required AppDate endDate,
    String? note,
  });

  Future<void> updateEventDefinition(EventDefinition definition);

  Future<void> deleteEventDefinition(int id);

  Future<AccountReturnRecord?> getLatestReturnRecord(int accountId);

  Future<AccountReturnRecord> saveReturnRecord({
    required int accountId,
    required AppSettings settings,
    required AppDate today,
    AppDate? lastActiveDate,
    AppDate? actualActivationDate,
    AppDate? actualExpiryDate,
    String? overrideReason,
  });

  Future<void> setPurchaseGiftReceived({
    required int accountId,
    required int eventDefinitionId,
    required bool received,
  });

  Future<Set<int>> getReceivedPurchaseGiftIds(int accountId);

  Future<List<ReturnTrackerItem>> listReturnTrackers({
    required AppSettings settings,
    required AppDate today,
  });

  Future<List<PurchasePriorityItem>> listPurchasePriorities({
    required AppSettings settings,
    required AppDate today,
  });
}
