# 반짝반짝 스케일링 (가제)

동물 환자의 치석을 문질러 벗겨내며 동물병원을 키우는 2D 인크리멘탈(방치형 + 클리커) 게임입니다.
본편 동물병원 게임의 스케일링 미니게임을 독립 게임으로 확장한 것입니다.

- 엔진: Godot 4.7.2 (GL Compatibility 렌더러)
- 화면: 본편과 같은 640×360 픽셀아트, 창 1280×720, 정수 배율
- 출시 목표: 스팀 2027년 3월, 이후 구글 플레이

## 지금 들어 있는 것 (진료실 프로토타입)

본편(Vet Clinic v0.9.39)의 스케일링 미니게임 손맛은 그대로 두고, 점수제를 빼고 인크리멘탈 규칙으로 바꿨습니다(A안).

- 시작 씬: `scenes/clinic.tscn`
- 마우스 왼쪽 버튼을 누른 채 움직여 진동 스케일러를 치석에 대면 깎입니다. 물 뿌리기와 좌우 면 뒤집기는 본편 그대로입니다. 비버테일 팁은 처음엔 빠져 있고, 나중에 아이템으로 넣을 수 있게 원본 코드는 남겨 뒀습니다.
- 시간 제한, 점수, 판정(PERFECT 등), 잇몸·이빨 감점은 없습니다. 위쪽 막대는 하루 남은 시간입니다. 하루는 30초로 시작하고 업그레이드로 최대 180초까지 늘어납니다.
- 깎는 기본 속도는 본편의 2배입니다 (`data/balance.json`의 `base_scrape_mult`).
- 코인: 깎아낸 치석 양만큼 + 이빨 하나 끝낼 때 보너스 + 한 마리 끝낼 때 보너스.
- 환자: 강아지, 고양이, 허스키 (본편 그림). 아래 줄에 대기 의자에 앉은 환자와 치료 끝나고 걸어 나가는 환자가 보입니다.
- 하루가 끝나면 정산 화면에서 업그레이드를 삽니다: 스케일러 강화(깎는 속도 +20%), 진료 시간 연장(하루 +10초, 최대 15번), 꼼꼼한 마무리(이빨 보너스 2배 확률 +2%), 동물보건사 고용(자동으로 치석을 깎음).
- 테스트용 단축키: F2를 누르면 하루가 바로 끝납니다.
- 언어 선택 메뉴가 생기기 전까지는 한국어로 고정되어 있습니다.

## 폴더 구조

| 경로 | 내용 |
| --- | --- |
| `scenes/clinic.tscn`, `scripts/clinic.gd` | 시작 씬: 진료 화면 + 정산·업그레이드 화면 |
| `scripts/clinic_scaling.gd` | 본편 미니게임을 이어받아 인크리멘탈 규칙으로 바꾼 진료 유닛 |
| `scripts/game_state.gd` | 코인, 일차, 업그레이드, 저장 (자동 로드 `GameState`) |
| `scripts/original/` | 본편에서 가져온 코드 (scaling_minigame.gd, Sfx, InputSetup, Events). 되도록 고치지 않습니다 |
| `scenes/original_scaling_test.tscn` | 본편 미니게임 원본을 그대로 돌려 보는 씬 |
| `assets/` | 본편 그림과 소리 (scaling, cpr, ui, audio, sprites, props) |
| `art_source/`, `tools/` | 원본 그림과 그림 생성 도구 |
| `data/balance.json` | 밸런스 수치 (코드 수정 없이 조정) |
| `localization/strings.csv` | 화면 글자 번역 키 (한국어, 영어) |
| `tests/` | 자동 점검 |

## 실행과 점검

Godot 4.7.2 에디터에서 폴더를 열고 F5로 실행합니다.

자동 점검:

```
godot --headless --path . --script res://tests/clinic_test.gd
godot --headless --path . --script res://tests/original_scaling_test.gd
```
