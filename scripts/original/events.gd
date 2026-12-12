extends Node
## 전역 이벤트 버스. 오브젝트가 UI를 직접 알지 못해도 메시지를 띄울 수 있습니다.

@warning_ignore("unused_signal")
signal message_requested(text: String)
## 처치가 하나 끝날 때마다 알림 (나중에 진료 기록/점수/돈 계산에 연결하면 됩니다)
@warning_ignore("unused_signal")
signal treatment_done(treatment_id: String)

## 메뉴 같은 UI가 열려 있는 동안 true. 플레이어 이동/상호작용을 막는 데 씁니다.
var ui_open := false
