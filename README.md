# 반짝반짝 스케일링 (가제)

동물 환자의 치석을 문질러 벗겨내며 동물병원을 키우는 2D 인크리멘탈(방치형 + 클리커) 게임입니다.
본편 동물병원 게임의 스케일링 미니게임을 독립 게임으로 확장한 것입니다.

- 엔진: Godot 4.7.2 (GL Compatibility 렌더러)
- 화면: 가로 16:9, 기준 해상도 1920×1080
- 출시 목표: 스팀 2027년 3월, 이후 구글 플레이

## 본편 스케일링 미니게임 (가져옴)

본편(Vet Clinic v0.9.39)의 스케일링 미니게임을 그대로 가져왔습니다. 지금 실행하면 이 미니게임이 먼저 뜹니다.

- 시작 씬: `scenes/original_scaling_test.tscn` (난이도 선택 → 한 판 → 결과, 강아지와 고양이 번갈아)
- 코드: `scripts/original/` (scaling_minigame.gd, 효과음 Sfx, 입력 InputSetup, Events)
- 그림: `assets/scaling`, 미니게임 UI 그림 `assets/cpr`, 커서 `assets/ui`, 소리 `assets/audio`
- 원본 그림과 그림 생성 도구: `art_source/`, `tools/build_scaling.py`
- 화면은 본편과 같이 640×360 픽셀아트, 창 1280×720, 정수 배율

## 1단계 프로토타입 (도형 버전)

- 진료 화면 1개: 마우스 왼쪽 버튼(또는 스페이스)을 누른 채 스케일러를 움직여 치석에 닿게 하면 문지른 만큼 깎입니다. 모바일은 손가락을 댄 채 움직이면 됩니다.
- 얼마나 문질러야 한 번 깎이는지는 `data/balance.json`의 `scrub_px_per_hit`(기본 40픽셀)로 조정합니다.
- 치석을 깨면 코인, 한 마리를 다 치료하면 마무리 보너스를 받습니다.
- 하루 일과(180초)가 끝나면 정산 화면에서 코인을 받고 업그레이드 3개(스케일러 강화, 정밀 팁, 동물보건사 고용)를 삽니다.
- 그림은 임시 도형입니다. 본편 에셋으로 바꿀 때는 `scripts/treatment_screen.gd`의 `_draw()`를 교체하면 됩니다.
- 테스트용 단축키: F2를 누르면 하루가 바로 끝납니다.

## 폴더 구조

| 경로 | 내용 |
| --- | --- |
| `scenes/main.tscn` | 시작 씬 |
| `scripts/game_state.gd` | 코인, 일차, 업그레이드, 저장 (자동 로드 `GameState`) |
| `scripts/main.gd` | 상단 바, 하루 타이머, 정산 화면 |
| `scripts/treatment_screen.gd` | 진료 유닛: 치아, 치석, 커서, 연출 |
| `data/balance.json` | 밸런스 수치 (코드 수정 없이 조정) |
| `localization/strings.csv` | 화면 글자 번역 키 (한국어, 영어) |
| `tests/smoke_test.gd` | 도형 프로토타입 자동 점검 |
| `tests/original_scaling_test.gd` | 가져온 미니게임 자동 점검 |

## 실행과 점검

Godot 4.7.2 에디터에서 폴더를 열고 실행합니다. 도형 프로토타입을 보려면 `scenes/main.tscn`을 열고 F6(현재 씬 실행)을 누르세요.

자동 점검:

```
godot --headless --path . --script res://tests/smoke_test.gd
godot --headless --path . --script res://tests/original_scaling_test.gd
```
