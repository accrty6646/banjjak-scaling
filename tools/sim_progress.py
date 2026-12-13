"""30분 흐름 확인용 경제 시뮬레이션 (임시 모델). 실행: python3 tools/sim_progress.py [플레이어 속도, 기본 0.2]
  플레이어가 정산마다 도구 교체, 병원 확장, 유닛 추가를 먼저 사고 나머지는 가장 싼 것부터 산다고 가정."""
import json, math, random, sys
b = json.load(open(__import__('os').path.join(__import__('os').path.dirname(__file__), '..', 'data', 'balance.json')))
U = {u['id']: u for u in b['upgrades']}
ST = {s['id']: s for s in b['tartar_stages']}
AN = {a['id']: a for a in b['animals']}
HS = b['hospitals']
P = float(sys.argv[1]) if len(sys.argv) > 1 else 0.2   # player work/sec per scrape_mult
OVER = 12.0   # settlement seconds
TRAVEL = 0.6  # seconds per tooth moving around
random.seed(1)
lv = {k: 0 for k in U}; coins = 0; run = 0.0; t = 0.0; day = 0
def cost(i): return int(U[i]['base_cost'] * U[i]['growth'] ** lv[i])
def maxed(i):
    if i == 'unit': return lv[i] >= lv['hospital']
    return 'max_level' in U[i] and lv[i] >= U[i]['max_level']
def mult(): return b['base_scrape_mult'] * (1 + lv['scaler'] * 0.2) * 2 ** lv['tool']
def helper(): return lv['helper'] * b['helper_speed'] * (1 + lv['training'] * 0.25)
def maxst(): return max([s['id'] for s in ST.values() if run >= s['unlock']] + [1])
def animals(): return [a for a in AN.values() if run >= a['unlock']]
def pen(st): return b['tool_penalty'] ** max(0, ST[st]['tool'] - lv['tool'])
def pmult(a, st): return ST[st]['reward'] * a['reward'] * HS[lv['hospital']]['mult']
def stage():
    m = maxst(); return m if m <= 1 or random.random() < 0.6 else random.randint(1, m - 1)
events = []; seen = set()
def ev(s):
    if s not in seen: seen.add(s); events.append((round(t / 60, 1), day, s))
while t < 60 * 45:
    day += 1
    L = b['day_length_sec'] + lv['hours'] * 10
    dt = 0; earned = 0
    delay = max(0.2, b['next_patient_delay_sec'] - lv['waiting'] * 0.1)
    while dt < L:
        a = random.choice(animals()); st = stage()
        work = 2 * a['teeth'] * ST[st]['work'] * a['work']
        rate = (P * mult() + helper() * 0.7) * pen(st)
        T = work / rate + a['teeth'] * 2 * TRAVEL / max(1, lv['tool'] + 1) ** 0.5 + delay
        frac = min(1, (L - dt) / T)
        raw = work * b['coin_per_work'] * frac + (a['teeth'] * 2 * b['tooth_bonus'] * (1 + lv['tip'] * 0.02) + b['patient_bonus']) * (1 if frac >= 1 else frac * 0.5)
        earned += raw * pmult(a, st) * (1 + lv['insurance'] * 0.05 * (frac >= 1))
        dt += T
    # extra units
    for i in range(lv['unit']):
        if helper() <= 0: break
        a = random.choice(animals()); st = stage()
        work = 2 * a['teeth'] * ST[st]['work'] * a['work']
        r = helper() * 0.7 * pen(st)
        n = L * r / work
        raw = work * 2 + a['teeth'] * 4 + 5
        earned += n * raw * pmult(a, st) * (1 + lv['insurance'] * 0.05)
    t += L + OVER
    coins += int(earned); run += int(earned)
    for s in ST.values():
        if run >= s['unlock']: ev('stage%d' % s['id'])
    for a in AN.values():
        if run >= a['unlock']: ev(a['id'])
    if run >= b['prestige']['min_total']: ev('PRESTIGE ready (golden %d)' % int(math.sqrt(run / b['prestige']['divisor'])))
    # buy: priority tool, hospital, unit, then cheapest
    while True:
        opts = [i for i in U if not maxed(i) and cost(i) <= coins]
        if not opts: break
        pr = [i for i in ('tool', 'hospital', 'unit') if i in opts]
        # save for tool if within reach (2 days)?
        pick = pr[0] if pr else min(opts, key=cost)
        coins -= cost(pick); lv[pick] += 1
        ev('%s %d' % (pick, lv[pick]) if pick in ('tool', 'hospital', 'unit') or (pick == 'helper' and lv[pick] == 1) else 'x')
print('P', P)
for e in events:
    if e[2] != 'x': print(e)
print('final day', day, 'min', round(t / 60, 1), 'run', run, lv)
