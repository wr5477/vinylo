"""Collect song lyrics from LRCLIB (lrclib.net) to measure dictionary coverage.

    python -I lyrics_fetch.py en <dir> [count [start]]   # Billboard Hot 100 songs since 1990 (<dir>/hot-100-current.csv)
    python -I lyrics_fetch.py ko <dir>           # songs of the Korean artists listed below
    python -I lyrics_fetch.py es <dir>           # of the Spanish-singing artists; ja: of the Japanese ones
    python -I lyrics_fetch.py wide <dir>         # es and ja, many more: the artists of lyrics_artists.txt, about 7,000 requests

Writes <dir>/<lang>.jsonl, one {"artist", "track", "lyrics"} per line, and picks up where a stopped run
left off ("wide": wide.jsonl with "lang", "genre" and "old", a song the narrow search finds too). Lyrics stay outside the repository (copyright): only word counts made from them are kept.
About one request per second, with LRCLIB's Retry-After honoured.
"""
import csv, json, os, re, sys, time, urllib.error, urllib.parse, urllib.request

UA = 'Vinylo-dict-tool/0.1 (https://github.com/wr5477/vinylo)'
lang, d = sys.argv[1], sys.argv[2]
count = int(sys.argv[3]) if len(sys.argv) > 3 else 3000
start = int(sys.argv[4]) if len(sys.argv) > 4 else 0  # a second worker takes songs from here on
sys.stdout.reconfigure(encoding='utf-8')
out_path = f'{d}/{lang}.jsonl' if not start else f'{d}/{lang}_{start}.jsonl'

KO_ARTISTS = '''아이유, BTS, 방탄소년단, BLACKPINK, 블랙핑크, TWICE, 트와이스, NewJeans, 뉴진스, IVE, 아이브, aespa
에스파, LE SSERAFIM, 르세라핌, (여자)아이들, Red Velvet, 레드벨벳, EXO, 엑소, SEVENTEEN, 세븐틴, Stray Kids, 스트레이 키즈
NCT 127, NCT DREAM, TXT, 투모로우바이투게더, BIGBANG, 빅뱅, 2NE1, 소녀시대, Girls' Generation, 샤이니, SHINee, 동방신기
슈퍼주니어, 원더걸스, 카라, f(x), 씨스타, 마마무, MAMAMOO, 에이핑크, Apink, 여자친구, GFRIEND, 오마이걸
OH MY GIRL, ITZY, 있지, Kep1er, STAYC, 스테이씨, fromis 9, 프로미스나인, 위너, WINNER, iKON, 아이콘
몬스타엑스, MONSTA X, 인피니트, 비스트, 하이라이트, B1A4, 빅스, VIXX, 틴탑, god, 지오디, 신화
H.O.T., 젝스키스, S.E.S., 핑클, 쿨, COOL, 터보, 서태지와 아이들, 김건모, 신승훈, 조성모, 김범수
박효신, 나얼, 브라운아이드소울, 성시경, 이승기, 이적, 김동률, 윤종신, 토이, 유희열, 015B, 이문세
이선희, 조용필, 김광석, 이승철, 임재범, 임창정, 백지영, 거미, 린, 윤하, 다비치, 태연
TAEYEON, 헤이즈, Heize, 백예린, 볼빨간사춘기, 악뮤, AKMU, 잔나비, 혁오, HYUKOH, 데이식스, DAY6
10cm, 십센치, 장범준, 버스커 버스커, 폴킴, Paul Kim, 멜로망스, MeloMance, 김나영, 이하이, 에일리, Ailee
소유, 정승환, 이무진, 임영웅, 영탁, 송가인, 장윤정, 홍진영, 박재범, Jay Park, 지코, ZICO
블락비, 크러쉬, Crush, 딘, DEAN, 자이언티, Zion.T, 에픽하이, Epik High, 다이나믹 듀오, Dynamic Duo, 빈지노
Beenzino, 사이먼 도미닉, 로꼬, Loco, 그레이, GRAY, 기리보이, 창모, CHANGMO, 이영지, pH-1, 비오
BE'O, 쿠기, 우원재, BewhY, 비와이, 염따, 릴보이, 키드밀리, 개코, 리쌍, MC몽, 싸이
PSY, 드렁큰 타이거, 윤미래, 타블로, 은지원, 태양, 지드래곤, G-DRAGON, 대성, 탑, 제니, JENNIE
로제, ROSÉ, 리사, 지수, JISOO, 정국, Jung Kook, 지민, Jimin, 뷔, V, 슈가
Agust D, RM, 진, Jin, 제이홉, j-hope, 청하, CHUNG HA, 선미, SUNMI, 현아, HyunA
보아, BoA, 비, Rain, 세븐, SE7EN, 휘성, 거북이, 코요태, 클론, 김종국, YB
윤도현, 넬, NELL, 국카스텐, 자우림, 체리필터, 버즈, Buzz, 노브레인, 크라잉넛, FT아일랜드, 씨엔블루
CNBLUE, 엔플라잉, N.Flying, 하이키, H1-KEY, QWER, 실리카겔, 너드커넥션, 최유리, 권진아, 정준일, 이소라
박정현, 김연우, 하동균, 노을, SG워너비, 엠씨더맥스, M.C the MAX, 포맨, 4MEN, 케이윌, K.will, 허각
정은지, 경서, 비비, BIBI, 이찬혁, 조이, JOY, 태민, TAEMIN, 백현, BAEKHYUN, 카이
KAI, 도경수, D.O., 디오, ENHYPEN, 엔하이픈, ATEEZ, 에이티즈, THE BOYZ, 더보이즈, TREASURE, 트레저
BOYNEXTDOOR, 보이넥스트도어, RIIZE, 라이즈, ZEROBASEONE, 제로베이스원, ILLIT, 아일릿, BABYMONSTER, 베이비몬스터, KISS OF LIFE, NMIXX
엔믹스, 우주소녀, WJSN, 러블리즈, Lovelyz, 이달의 소녀, LOONA, 브레이브걸스, Brave Girls, 미쓰에이, miss A, 수지
애프터스쿨, 시크릿, 티아라, T-ARA'''


ES_ARTISTS = '''Bad Bunny, Karol G, Shakira, J Balvin, Maluma, Ozuna, Daddy Yankee, Rauw Alejandro, Feid, Anuel AA, Myke Towers, Farruko
Nicky Jam, Wisin & Yandel, Don Omar, Tego Calderón, Ivy Queen, Becky G, Natti Natasha, Young Miko, Eladio Carrión, Mora, Jhayco, Arcángel
Sech, Manuel Turizo, Camilo, Sebastián Yatra, Luis Fonsi, Enrique Iglesias, Ricky Martin, Chayanne, Luis Miguel, Alejandro Sanz, Rosalía, Quevedo
Aitana, C. Tangana, Melendi, Pablo Alborán, La Oreja de Van Gogh, Estopa, Camela, Niña Pastori, Juanes, Carlos Vives, Fonseca, Morat, Reik
Jesse & Joy, Ha*Ash, Sin Bandera, Camila, Julieta Venegas, Natalia Lafourcade, Mon Laferte, Café Tacvba, Maná, Caifanes, Zoé, Molotov
Soda Stereo, Gustavo Cerati, Los Fabulosos Cadillacs, Charly García, Fito Páez, Andrés Calamaro, Duki, Bizarrap, Trueno, Nicki Nicole
Tini, Maria Becerra, Emilia, Paulo Londra, Wos, Cazzu, Khea, La Joaqui, Peso Pluma, Natanael Cano, Junior H, Fuerza Regida, Grupo Frontera
Eslabon Armado, Carin León, Christian Nodal, Banda MS, Grupo Firme, Los Tigres del Norte, Vicente Fernández, Joan Sebastian, Selena
Romeo Santos, Aventura, Prince Royce, Juan Luis Guerra, Elvis Crespo, El Alfa, Tokischa, Marc Anthony, Rubén Blades, Celia Cruz, Héctor Lavoe
Willie Colón, El Gran Combo, Víctor Manuelle, Gilberto Santa Rosa, Residente, Calle 13, Juan Gabriel, Rocío Dúrcal, José José, Mercedes Sosa'''
JA_ARTISTS = '''YOASOBI, 米津玄師, あいみょん, Official髭男dism, 藤井風, 優里, Ado, Vaundy, King Gnu, back number, Mrs. GREEN APPLE, RADWIMPS
宇多田ヒカル, 椎名林檎, 東京事変, スピッツ, Mr.Children, サザンオールスターズ, 桑田佳祐, B'z, GLAY, L'Arc~en~Ciel, X JAPAN, LUNA SEA
BUMP OF CHICKEN, ASIAN KUNG-FU GENERATION, ONE OK ROCK, サカナクション, クリープハイプ, KANA-BOON, SEKAI NO OWARI, ゲスの極み乙女, 緑黄色社会
いきものがかり, YUI, miwa, aiko, 中島みゆき, 松任谷由実, 竹内まりや, 山下達郎, 大貫妙子, 松原みき, 杏里, 中森明菜, 松田聖子, 山口百恵
安室奈美恵, 浜崎あゆみ, 倉木麻衣, MISIA, 平井堅, 秦基博, 星野源, 福山雅治, 嵐, SMAP, King & Prince, Snow Man, SixTONES, なにわ男子
乃木坂46, 櫻坂46, 日向坂46, AKB48, モーニング娘。, Perfume, きゃりーぱみゅぱみゅ, NiziU, LiSA, Aimer, EGOIST, supercell, ClariS, 藍井エイル
ずっと真夜中でいいのに。, ヨルシカ, Eve, ryo, DECO*27, ハチ, wowaka, 初音ミク, 40mP, HoneyWorks, 幾田りら, 新しい学校のリーダーズ, Creepy Nuts
RIP SLYME, KICK THE CAN CREW, ケツメイシ, HY, MONGOL800, かりゆし58, BEGIN, ZARD, 大塚愛, 絢香, コブクロ, ゆず, 斉藤和義, 奥田民生'''


def get(url):
    while True:
        req = urllib.request.Request(url, headers={'User-Agent': UA})
        try:
            with urllib.request.urlopen(req, timeout=30) as r:
                time.sleep(1.0)
                return json.load(r)
        except urllib.error.HTTPError as e:
            if e.code == 404:
                time.sleep(1.0)
                return None
            if e.code == 429:
                wait = int(e.headers.get('Retry-After') or 30)
                print(f'  429, waiting {wait}s', flush=True)
                time.sleep(wait)
                continue
            print(f'  HTTP {e.code}, waiting 10s', flush=True)
            time.sleep(10)
        except Exception as e:
            print(f'  {type(e).__name__}, waiting 10s', flush=True)
            time.sleep(10)


def norm(s):
    return re.sub(r'\W+', '', s.lower())


def wide():
    """One worker for both languages, artists shuffled, so that a run stopped early is still even."""
    import random
    groups, words = [], {}
    for l in open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'lyrics_artists.txt'), encoding='utf-8'):
        if l.strip() and l[0] != '#':
            la, genre, names = l.rstrip('\n').split('\t')
            names = [n.strip() for n in names.split(';')]
            if genre == 'words':
                words[la] = names
            else:
                groups += [(la, genre, n) for n in names]
    first = {(la, norm(n)): (la, 'first list', n) for la, t in (('es', ES_ARTISTS), ('ja', JA_ARTISTS)) for n in map(str.strip, re.split(r'[,\n]', t)) if n}
    rest = list({(la, norm(n)): (la, g, n) for la, g, n in groups if (la, norm(n)) not in first}.values())
    random.Random(7).shuffle(rest)
    singers = [*first.values(), *rest]
    # every singer once, then again with a word: the search gives only 20 songs
    jobs = [(la, g, n, n, g == 'first list') for la, g, n in singers]
    for k in range(4):
        jobs += [(la, g, n, f'{n} {words[la][(i + k * 3) % len(words[la])]}', False) for i, (la, g, n) in enumerate(singers)]
    p = f'{d}/wide.jsonl'
    done = {(j['lang'], j['q']) for j in map(json.loads, open(p, encoding='utf-8')) if 'n' in j} if os.path.exists(p) else set()
    few = set()   # nothing much by the name alone: no more of it
    with open(p, 'a', encoding='utf-8') as f:
        for i, (la, g, n, q, old) in enumerate(jobs):
            if (la, q) in done or (la, n) in few:
                continue
            hits = [h for h in get('https://lrclib.net/api/search?' + urllib.parse.urlencode({'q': q})) or [] if h.get('plainLyrics')]
            if q == n and len(hits) < 15:
                few.add((la, n))
            for h in hits:
                f.write(json.dumps({'lang': la, 'genre': g, 'by': n, 'old': old, 'artist': h['artistName'], 'track': h['trackName'], 'lyrics': h['plainLyrics']}, ensure_ascii=False) + '\n')
            f.write(json.dumps({'lang': la, 'q': q, 'n': len(hits)}, ensure_ascii=False) + '\n')
            f.flush()
            if i % 100 == 0:
                print(f'  {i}/{len(jobs)}', flush=True)


if lang == 'wide':
    wide()
    sys.exit()

done = set()
if os.path.exists(out_path):
    for line in open(out_path, encoding='utf-8'):
        try:
            done.add(json.loads(line)['q'])
        except ValueError:
            pass  # a line cut short when a run was stopped
out = open(out_path, 'a', encoding='utf-8')


def write(q, artist, track, lyrics):
    out.write(json.dumps({'q': q, 'artist': artist, 'track': track, 'lyrics': lyrics}, ensure_ascii=False) + '\n')
    out.flush()


if lang == 'en':
    best = {}
    for r in csv.DictReader(open(f'{d}/hot-100-current.csv', encoding='utf-8')):
        if r['chart_week'] < '1990':
            continue
        k = (r['title'], r['performer'])
        wk, peak = int(r['wks_on_chart']), int(r['peak_pos'])
        if k not in best or (wk, -peak) > best[k]:
            best[k] = (wk, -peak)
    songs = sorted(best, key=lambda k: best[k], reverse=True)[:count]
    print(f'{len(songs)} songs, {len(done)} done', flush=True)
    for i, (title, performer) in enumerate(songs):
        if i < start:
            continue
        q = f'{title}\t{performer}'
        if q in done:
            continue
        artist = re.split(r'\s+(?:Featuring|Feat\.?|With|Duet With|&|X|x|And)\s+|,', performer)[0].strip()
        p = {'track_name': title, 'artist_name': artist}
        j = get('https://lrclib.net/api/get?' + urllib.parse.urlencode(p))
        if not (j and j.get('plainLyrics')):
            hits = get('https://lrclib.net/api/search?' + urllib.parse.urlencode(p)) or []
            hits = [h for h in hits if h.get('plainLyrics') and norm(h['trackName']).startswith(norm(title)[:12])]
            j = hits[0] if hits else None
        write(q, artist, title, (j or {}).get('plainLyrics') or '')
        if i % 50 == 0:
            print(f'  {i}/{len(songs)}', flush=True)
else:
    names = list(dict.fromkeys(n.strip() for n in re.split(r'[,\n]', {'ko': KO_ARTISTS, 'es': ES_ARTISTS, 'ja': JA_ARTISTS}[lang]) if n.strip()))
    print(f'{len(names)} artist names, {len(done)} done', flush=True)
    for name in names:
        if name in done:
            continue
        hits = get('https://lrclib.net/api/search?' + urllib.parse.urlencode({'q': name})) or []
        for h in hits:
            if h.get('plainLyrics'):
                write(name, h['artistName'], h['trackName'], h['plainLyrics'])
        write(name, '', '', '')  # marks the name as searched
        print(f'  {name}: {len(hits)}', flush=True)
