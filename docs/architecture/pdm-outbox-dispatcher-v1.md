# PDM RabbitMQ Outbox / Dispatcher — foundation v1

## Status

The repository contains Outbox persistence, a manually invoked Dispatcher and a source-side event subscription for the three PDM element catalogs. The event subscription queues the initial registration request in the same transaction as the source item write. The Dispatcher is not enabled as a scheduled job.

## Guarantees

- Outbox insertion requires an active caller transaction.
- A MessageId reused with different JSON or a different destination is rejected.
- Only `pdm_to_eor_events` and `pdm_to_erp_events` are accepted.
- The Dispatcher publishes outside the database transaction.
- Publication uses default exchange, queue name as routing key, persistent delivery, mandatory routing and Publisher Confirms.
- The record becomes Sent only after a certain confirmed and routed result.
- Retries preserve the original MessageId and JSON.
- A lease owner and fencing check prevent a stale worker from finalizing another worker's lease.

## Initial registration flow

1. The event subscription listens to writes of `aps_ЭлементыИзделия`, `aps_ЭлементыТехнологии` and `aps_ЭлементыСправочников`.
2. It resolves the `Номенклатура` property and ignores unlinked items.
3. It prevents duplicate registration by checking the EOR mapping and existing Outbox registration message.
4. It builds an initial snapshot from the PDM nomenclature catalog plus the source element's typed engineering parameters.
5. It inserts `RegisterEntityRequested` into Outbox in the source write transaction.
6. When PDM Inbox receives `EntityRegistrationConfirmed`, it atomically stores the EOR mapping and queues `NomenclatureSnapshotPublished` to ERP using the original registered snapshot.

Subsequent updates of already registered items are deliberately not emitted yet; they require the EOR revision/update consumer contract to be completed first.

## Execution boundary

Entry point: `ПДМ_RabbitMQOutbox.ОпубликоватьПакетИзФайла(Лимит)`.

The entry point is manual. Do not add a scheduled job or run against production until the source-field/lifecycle mapping, business event producer, installed DLL and test queue policies have been verified and the PDM → EOR → PDM flow has passed.

The source-side event producer must supply the complete Envelope, including MessageId, SourceSystemInstance, SourceObjectId, EntityType, EventType, SchemaVersion, EntityVersion, CorrelationId, CausationId, PayloadHash and Payload. The agreed full snapshot event name is `NomenclatureSnapshotPublished`.
