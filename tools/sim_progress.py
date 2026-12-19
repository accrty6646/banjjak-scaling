"""진행 흐름 확인용 경제 시뮬레이션 (임시 모델). 실행: python3 tools/sim_progress.py [플레이어 속도, 기본 0.2]
  플레이어 깎는 양(작업량/초) = 속도 P × 긁는 속도 배율(1+효과)^레벨 × 힘 조건(힘≥단단함이면 1, 아니면 weak_eff×(힘/단단함)²) × (범위/6)²
  정산마다 도구 교체 > 병원 확장 > 유닛 > 가장 싼 것 순으로 삼 (잠긴 항목은 못 삼)."""
import json, math, random, sys, os
b = json.load(open(os.environ.get('BALANCE') or os.path.join(os.path.dirname(__file__), '..', 'data', 'balance.json')))
U = {u['id']: u for u in b['upgrades']}
ST = {s['id']: s for s in b['tartar_stages']}
AN = {a['id']: a for a in b['animals']}
HS = b['hospitals']
P = float(sys.argv[1]) if len(sys.argv) > 1 else 0.2
OVER, TRAVEL = 12.0, 0.6
random.seed(1)
lv = {k: 0 for k in U}; coins = 0; run = 0.0; t = 0.0; day = 0
cost = lambda i: int(U[i]['base_cost'] * U[i]['growth'] ** lv[i])
def locked(i):
    r = U[i].get('requires'); return bool(r) and lv[r['id']] < r['level']
def maxed(i):
    if i == 'unit': return lv[i] >= lv['hospital']
    if i == 'helper': return lv[i] >= min(8, 2 * (1 + lv['unit']))
    return 'max_level' in U[i] and lv[i] >= U[i]['max_level']
TPL = b['tool_power_levels']
tool = lambda: max(i for i, n in enumerate(TPL) if lv['power'] >= n)
mult = lambda: b['base_scrape_mult'] * (1 + U['power'].get('speed', 0.1)) ** lv['power']   # 스케일러 강화 하나가 힘과 속도를 같이
LB = b.get('lightning', {})
def bolt_work():
    # 번개: 1초에 rate 번, 하나가 스케일러 sec 초어치를 반지름 br 안에, 연쇄만큼 여러 곳. 치석에 닿아 있는 시간 절반으로 셈
    if lv.get('lightning', 0) <= 0: return 0.0
    rate = LB['base_rate'] + LB['rate_step'] * (lv['lightning'] - 1)
    sec = LB['dmg_sec'] * (1 + lv['bolt_power'] * U['bolt_power']['effect'])
    br = LB['radius'] + lv['bolt_power'] * 0.3
    return rate * sec * min(2.0, (br / 6.0) ** 2) * (1 + lv['bolt_chain']) * 0.5
power = lambda: b['base_power'] + lv['power'] * U['power']['effect'] + tool() * b['tool_power']
radius = lambda: b['base_radius'] + lv['range'] * U['range']['effect'] + tool() * b['tool_radius']
area = lambda: min(2.0, (radius() / 6.0) ** 2)
eff = lambda st: 1.0 if power() >= ST[st]['hardness'] * 0.9999 else b['weak_eff'] * (power() / ST[st]['hardness']) ** 2
hspeed = lambda: b['helper_speed'] * (1 + lv['training'] * U['training']['effect'])
focus = lambda: min(1.0, 0.3 + lv['focus'] * U['focus']['effect'])
helper = lambda: min(2, lv['helper']) * hspeed() * (0.4 + 0.6 * focus())   # 본 의자에는 2명까지
NEED = b['unlock_tiers']
tartar = 0.0
tier = lambda: max(i + 1 for i, n in enumerate(NEED) if tartar * b['tartar_unit'] >= n)
maxst = lambda: max([s['id'] for s in ST.values() if s['tier'] <= tier()] + [1])
animals = lambda: [a for a in AN.values() if a['tier'] <= tier()]
pmult = lambda a, st: ST[st]['reward'] * a['reward'] * HS[lv['hospital']]['mult']
def stage():
    # 열린 단계는 같은 비율, 중증 환자 의뢰 레벨마다 가장 높은 단계 +6%
    m = maxst(); top = min(0.9, 1.0 / m + lv['referral'] * U['referral']['effect'])
    return m if m <= 1 or random.random() < top else random.randint(1, m - 1)
def gem_bonus():
    # 보석 치석: 한 면에 확률 c 로 약 7칸(한 면 약 150칸 중)이 ×g 코인
    if lv['gem'] <= 0: return 1.0
    c = min(0.92, 0.2 + (lv['gem'] - 1) * U['gem']['effect']); g = 6 + (lv['gem'] - 1) * 1
    return 1 + c * 7 / 150 * (g - 1)
events = []; seen = set()
def ev(s):
    if s not in seen: seen.add(s); events.append((round(t / 60, 1), day, s))
LIMIT = float(sys.argv[2]) if len(sys.argv) > 2 else 120
lasttool = 0
LEASE = b.get('lease')
lease_no, lease_d0, term_earned, rent = 1, 1, 0, 0
UNIT_EFF = float(os.environ.get('UNIT_EFF', 1.0))
RESERVE = os.environ.get('RESERVE', '1') == '1'   # 1: 임대료를 남겨 두고 삼, 0: 다 써 버림
while t < 60 * LIMIT:
    day += 1
    L = b['day_length_sec'] + lv['hours'] * U['hours']['effect']
    dt = 0; earned = 0
    delay = max(0.2, b['next_patient_delay_sec'] - lv['waiting'] * 0.1)
    while dt < L:
        a = random.choice(animals()); st = stage()
        work = 2 * a['teeth'] * ST[st]['work'] * a['work']
        rate = ((P * mult() + helper()) * area() + bolt_work() * mult()) * eff(st)
        T = work / rate + a['teeth'] * 2 * TRAVEL / math.sqrt(area()) + delay
        frac = min(1, (L - dt) / T)
        earned += (work * b['coin_per_work'] * frac + (a['teeth'] * 2 * b['tooth_bonus'] + b['patient_bonus']) * (1 if frac >= 1 else frac * 0.3)) * pmult(a, st) * gem_bonus() * (1 + lv['insurance'] * 0.05 * (frac >= 1))
        dt += T
        tartar += work * frac
    for i in range(lv['unit']):
        nh = max(0, min(2, lv['helper'] - 2 * (i + 1)))
        if nh <= 0: continue
        a = random.choice(animals()); st = stage()
        work = 2 * a['teeth'] * ST[st]['work'] * a['work']
        r = nh * hspeed() * UNIT_EFF * (0.5 + 0.5 * focus()) * eff(st) * area()
        earned += L * r / work * (work * b['coin_per_work'] + a['teeth'] * 4 + 5) * pmult(a, st)
        tartar += L * r
    if day == 1: ev('day1 earned %d' % earned)
    if os.environ.get('LOG_DAYS'): print('D%d t=%.1f earned=%d run=%d tier=%d tartar=%d' % (day, (t + L + OVER) / 60, earned, run + int(earned), tier(), tartar * b['tartar_unit']))
    t += L + OVER
    coins += int(earned); run += int(earned)
    if LEASE:
        term_earned += int(earned)
        if day == lease_d0 + LEASE['days'] - 1:
            if coins < rent:
                print('EVICTED day %d t=%.1f lease %d rent %d coins %d golden %d tier %d' % (day, t / 60, lease_no, rent, coins, int(math.sqrt(run / b['prestige']['divisor'])), tier()))
                break
            coins -= rent; lease_no += 1; lease_d0 = day + 1
            R = LEASE['rates']; rent = math.ceil(earned * R[min(lease_no - 1, len(R) - 1)]); term_earned = 0
            ev('lease %d rent %d' % (lease_no, rent))
    BOSS = b.get('boss')
    if BOSS and tier() >= 6 and tartar * b['tartar_unit'] >= BOSS['tartar_goal'] * (1 - lv['research'] * U['research']['effect']):
        A = AN[BOSS['animal']]; S = ST[BOSS['stage']]
        bw = 2 * A['teeth'] * S['work'] * A['work'] * max(0.3, 1 - lv['thin'] * U['thin']['effect'])
        br = ((P * mult() + helper()) * area() + bolt_work() * mult()) * eff(BOSS['stage'])
        if os.environ.get('BOSS_LV') and 'BOSSLV' not in seen: seen.add('BOSSLV'); print('BOSSLV', {k: v for k, v in lv.items() if v})
        ev('BOSS ready: clear %.0fs (limit %ds) power %d rate %.0f travel %.0f' % (bw / br, BOSS['time_sec'], power(), br, A['teeth'] * 2 * TRAVEL / math.sqrt(area())))
    ev('tier%d' % tier()); ev('T%d pw%d' % (tier(), lv['power'])); ev('run %d @%.0f' % (run, t/60)) if day % 2 == 0 else None
    if run >= 7e8: ev('PRESTIGE ready (golden %d)' % int(math.sqrt(run / b['prestige']['divisor'])))
    while True:
        opts = [i for i in U if not locked(i) and not maxed(i) and cost(i) <= coins - (rent if LEASE and RESERVE else 0)]
        if not opts: break
        pr = [i for i in ('hospital', 'unit') if i in opts]
        pick = pr[0] if pr else min(opts, key=cost)
        coins -= cost(pick); lv[pick] += 1
        ev('%s %d' % (pick, lv[pick]) if pick in ('hospital', 'unit') or lv[pick] == 1 else 'x')
        if tool() != lasttool: lasttool = tool(); ev('TOOL %d (power %d)' % (tool(), lv['power']))
for e in events:
    if e[2] != 'x': print(e)
print('final day', day, 'min', round(t / 60, 1), 'run', run, lv)
