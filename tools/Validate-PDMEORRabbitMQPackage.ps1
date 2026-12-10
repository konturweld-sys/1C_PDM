[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot

function Assert-True {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw $Message }
}

$required = @(
    "Configuration.xml",
    "InformationRegisters/ПДМ_СвязиEOR.xml",
    "InformationRegisters/ПДМ_ВходящиеСобытияEOR.xml",
    "InformationRegisters/ПДМ_ИсходящиеСообщенияEOR.xml",
    "EventSubscriptions/ПДМ_RabbitMQПриЗаписиЭлементов.xml",
    "CommonModules/ПДМ_RabbitMQТранспорт.xml",
    "CommonModules/ПДМ_RabbitMQТранспорт/Ext/Module.bsl",
    "CommonModules/ПДМ_RabbitMQInbox.xml",
    "CommonModules/ПДМ_RabbitMQInbox/Ext/Module.bsl",
    "CommonModules/ПДМ_RabbitMQConsumer.xml",
    "CommonModules/ПДМ_RabbitMQConsumer/Ext/Module.bsl",
    "CommonModules/ПДМ_RabbitMQOutbox.xml",
    "CommonModules/ПДМ_RabbitMQOutbox/Ext/Module.bsl"
)

foreach ($relative in $required) {
    $path = Join-Path $RepoRoot $relative
    Assert-True (Test-Path -LiteralPath $path -PathType Leaf) "Required file is missing: $relative"
    if ($relative.EndsWith(".xml")) {
        try { [xml](Get-Content -LiteralPath $path -Raw -Encoding UTF8) | Out-Null }
        catch { throw "Invalid XML: $relative. $($_.Exception.Message)" }
    }
}

$config = Get-Content -LiteralPath (Join-Path $RepoRoot "Configuration.xml") -Raw -Encoding UTF8
foreach ($name in @("ПДМ_RabbitMQТранспорт","ПДМ_RabbitMQInbox","ПДМ_RabbitMQConsumer","ПДМ_RabbitMQOutbox")) {
    Assert-True ($config.Contains("<CommonModule>$name</CommonModule>")) "Configuration.xml does not register $name"
}
foreach ($name in @("ПДМ_СвязиEOR","ПДМ_ВходящиеСобытияEOR","ПДМ_ИсходящиеСообщенияEOR")) {
    Assert-True ($config.Contains("<InformationRegister>$name</InformationRegister>")) "Configuration.xml does not register $name"
}
Assert-True (-not $config.Contains("<ScheduledJob>ПДМ_RabbitMQConsumer</ScheduledJob>")) "Consumer must not be registered as an automatic scheduled job"

$consumer = Get-Content -LiteralPath (Join-Path $RepoRoot "CommonModules/ПДМ_RabbitMQConsumer/Ext/Module.bsl") -Raw -Encoding UTF8
$inbox = Get-Content -LiteralPath (Join-Path $RepoRoot "CommonModules/ПДМ_RabbitMQInbox/Ext/Module.bsl") -Raw -Encoding UTF8
$transport = Get-Content -LiteralPath (Join-Path $RepoRoot "CommonModules/ПДМ_RabbitMQТранспорт/Ext/Module.bsl") -Raw -Encoding UTF8
$outbox = Get-Content -LiteralPath (Join-Path $RepoRoot "CommonModules/ПДМ_RabbitMQOutbox/Ext/Module.bsl") -Raw -Encoding UTF8
$inbox = Get-Content -LiteralPath (Join-Path $RepoRoot "CommonModules/ПДМ_RabbitMQInbox/Ext/Module.bsl") -Raw -Encoding UTF8
$eventSubscription = Get-Content -LiteralPath (Join-Path $RepoRoot "EventSubscriptions/ПДМ_RabbitMQПриЗаписиЭлементов.xml") -Raw -Encoding UTF8

Assert-True ($consumer.Contains('"eor_to_pdm_events"')) "Consumer queue is incorrect"
$processIndex = $consumer.IndexOf("ПДМ_RabbitMQInbox.ОбработатьСобытиеRabbitMQ")
$ackIndex = $consumer.IndexOf("ПДМ_RabbitMQТранспорт.ПодтвердитьСообщение")
Assert-True ($processIndex -ge 0 -and $ackIndex -gt $processIndex) "ACK must follow Inbox processing"
Assert-True ($inbox.Contains('"EntityRegistrationConfirmed"') -and $inbox.Contains("PayloadEntityVersion <> EntityVersion")) "Inbox event type/version check is missing"
Assert-True ($inbox.Contains("ПДМ_СвязиEOR.СоздатьМенеджерЗаписи")) "Corporate identity mapping write is missing"
Assert-True ($inbox.Contains("ПДМ_ВходящиеСобытияEOR.СоздатьМенеджерЗаписи")) "Inbox persistence is missing"
Assert-True ($inbox.Contains("НачатьТранзакцию()") -and $inbox.Contains("ЗафиксироватьТранзакцию()")) "Transactional persistence is missing"
Assert-True ($transport.Contains("BasicConsume") -and $transport.Contains("BasicConsumeMessage") -and $transport.Contains("BasicAck")) "Manual-ACK transport calls are missing"
Assert-True (-not $transport.Contains("DeclareQueue") -and -not $transport.Contains("DeclareExchange")) "Transport must not declare broker topology"
Assert-True ($transport.Contains("BasicPublishConfirmed")) "Transport must use Publisher Confirms"
Assert-True ($outbox.Contains("ТранзакцияАктивна()") -and $outbox.Contains("ПоставитьСообщениеВТранзакции")) "Outbox enqueue requires the caller transaction"
Assert-True ($outbox.Contains("ВладелецАренды") -and $outbox.Contains("ИдентификаторОбработчика") -and $outbox.Contains("Fencing")) "Outbox dispatcher uses lease fencing"
Assert-True ($outbox.Contains("pdm_to_eor_events") -and $outbox.Contains("pdm_to_erp_events")) "Outbox supports only the approved PDM routes"
Assert-True ($outbox.Contains("ОпубликоватьПодтвержденно") -and $outbox.Contains("MessageId")) "Outbox publishes with stable MessageId"
Assert-True ($outbox.Contains("ПриЗаписиЭлементаPDM") -and $outbox.Contains("RegisterEntityRequested")) "PDM source write event creates the initial registration request"
Assert-True ($outbox.Contains("NomenclatureSnapshotPublished") -and $outbox.Contains("ОбработатьПодтверждениеРегистрацииВТранзакции")) "ERP snapshot is queued only after EOR confirmation"
Assert-True ($inbox.Contains("ОбработатьПодтверждениеРегистрацииВТранзакции")) "PDM Inbox writes the ERP Outbox event in the confirmation transaction"

Write-Host "PDM EOR RabbitMQ package: static checks passed."
