/// The forms of an English word its card lists (QA #129): a verb's past, past participle and future
/// (will go), and the plural of a noun that has one.
library;

/// A form's name in Korean, as the dictionary names them, and the form: (과거, went).
typedef EnForm = (String name, String form);

/// "go went gone": base, past, past participle; one form after the base is both.
const _verbs = '''
arise arose arisen|awake awoke awoken|bear bore borne|beat beat beaten|become became become|begin began begun|behold beheld|bend bent|bet bet|bite bit bitten
bind bound|bleed bled|blow blew blown|break broke broken|breed bred|bring brought|broadcast broadcast|build built|burst burst|buy bought|cast cast|catch caught
choose chose chosen|cling clung|come came come|cost cost|creep crept|cut cut|deal dealt|dig dug|do did done|draw drew drawn|drink drank drunk|drive drove driven
eat ate eaten|fall fell fallen|feed fed|feel felt|fight fought|find found|flee fled|fling flung|fly flew flown|forbid forbade forbidden|foresee foresaw foreseen
forget forgot forgotten|forgive forgave forgiven|forsake forsook forsaken|freeze froze frozen|get got gotten/got|give gave given|go went gone|grind ground
grow grew grown|hang hung|have had|hear heard|hide hid hidden|hit hit|hold held|hurt hurt|keep kept|know knew known|lay laid|lead led|leave left|lend lent|let let
lose lost|make made|mean meant|meet met|mislead misled|mistake mistook mistaken|misunderstand misunderstood|overcome overcame overcome|overhear overheard
overtake overtook overtaken|pay paid|put put|quit quit|read read|rebuild rebuilt|repay repaid|rewrite rewrote rewritten|rid rid|ride rode ridden|ring rang rung
rise rose risen|run ran run|say said|see saw seen|seek sought|sell sold|send sent|set set|shake shook shaken|shed shed|shine shone|shoot shot|shrink shrank shrunk
shut shut|sing sang sung|sink sank sunk|sit sat|slay slew slain|sleep slept|slide slid|sling slung|slit slit|speak spoke spoken|spend spent|spin spun|spit spat
split split|spread spread|spring sprang sprung|stand stood|steal stole stolen|stick stuck|sting stung|stink stank stunk|stride strode stridden|strike struck
string strung|strive strove striven|swear swore sworn|sweep swept|swell swelled swollen|swim swam swum|swing swung|take took taken|teach taught|tear tore torn
tell told|think thought|throw threw thrown|thrust thrust|tread trod trodden|undergo underwent undergone|understand understood|undertake undertook undertaken
undo undid undone|overlay overlaid|inlay inlaid|mislay mislaid|babysit babysat|partake partook partaken|smite smote smitten|beget begot begotten|forgo forwent forgone|befall befell befallen|uphold upheld|upset upset|wake woke woken|wear wore worn|weave wove woven|weep wept|win won|wind wound|withdraw withdrew withdrawn
withhold withheld|withstand withstood|wring wrung|write wrote written|be was/were been|can could|will would
burn burned/burnt|dream dreamed/dreamt|dwell dwelt/dwelled|kneel knelt/kneeled|lean leaned/leant|leap leaped/leapt|learn learned/learnt|light lit/lighted
smell smelled/smelt|spell spelled/spelt|spill spilled/spilt|spoil spoiled/spoilt|sneak sneaked/snuck|bless blessed/blest|speed sped/speeded|bid bid
prove proved proven/proved|show showed shown|sew sewed sewn|shave shaved shaved/shaven|sow sowed sown|mow mowed mown''';

/// lie is two verbs: 거짓말하다, and 눕다.
const _lie = [('과거', 'lied (거짓말하다), lay (눕다)'), ('과거분사', 'lied, lain')];

const _plurals = '''
man men|woman women|child children|foot feet|tooth teeth|goose geese|mouse mice|louse lice|ox oxen|person people|life lives|wife wives|knife knives|half halves
self selves|leaf leaves|shelf shelves|bookshelf bookshelves|thief thieves|wolf wolves|werewolf werewolves|scarf scarves|calf calves|loaf loaves|elf elves|hoof hooves
dwarf dwarves|housewife housewives|midwife midwives|afterlife afterlives|gentleman gentlemen|policeman policemen|fireman firemen|fisherman fishermen
businessman businessmen|salesman salesmen|freshman freshmen|chairman chairmen|madman madmen|spokesman spokesmen|grandchild grandchildren|schoolchild schoolchildren
crisis crises|analysis analyses|basis bases|oasis oases|diagnosis diagnoses|hypothesis hypotheses|thesis theses|emphasis emphases|metamorphosis metamorphoses
phenomenon phenomena|criterion criteria|stimulus stimuli|cactus cacti|fungus fungi|nucleus nuclei|bacterium bacteria|curriculum curricula|medium media
millennium millennia|index indices/indexes|matrix matrices|appendix appendices|formula formulas/formulae|antenna antennas/antennae|sheep sheep|deer deer|fish fish
species species|series series|aircraft aircraft|spacecraft spacecraft|offspring offspring|squid squid|trout trout|quiz quizzes|gas gases|sport sports|logo logos|axe axes|axis axes
christian christians|mechanic mechanics|landlady landladies|stomachache stomachaches|café cafés|spokesperson spokespeople|craftsman craftsmen|nobleman noblemen|seaman seamen|postman postmen|foreman foremen
statesman statesmen|englishman englishmen|workman workmen|countryman countrymen|sportsman sportsmen|cameraman cameramen|snowman snowmen|parenthesis parentheses|synopsis synopses|synthesis syntheses''';

Map<String, List<String>> _read(String table) => {
      for (final row in table.split(RegExp(r'[|\n]')))
        if (row.isNotEmpty) row.substring(0, row.indexOf(' ')): row.substring(row.indexOf(' ') + 1).split(' '),
    };
final Map<String, List<String>> irregularVerbs = _read(_verbs), irregularPlurals = _read(_plurals);

/// Nouns that are not counted in the sense a learner meets first (music, water): no plural is shown, though the
/// dictionary knows the -s form. Chosen by hand (Claude, 2026-12-30); -ism words are left out by their ending.
final Set<String> _uncounted = '''
abundance abuse accountability accuracy acne acrylic advice affection aggression air alcohol ammo ammunition android anger anime anticipation apparel
applause april architecture arithmetic armor armour attention attire austerity backlash bacon bail bandwidth baseball basketball bbq beef behavior
behaviour biotechnology bitcoin blood bourbon brass bread bronze brotherhood brutality bullshit butter camouflage candy carbon cargo cash cctv cement
cereal chalk champagne charcoal cheese chemistry chemotherapy chicken childhood chocolate christmas citizenship clay clothing coal coffee coke cola
commonwealth competence confidence confusion congregation congress consciousness conservation consumption contamination cooperation copper corn
corruption cotton countryside cream cricket crypto cultivation dairy damage daycare daylight decor dementia democracy denim dependence dependency
despair determination devotion dew diesel dignity discrimination disgust disrespect divinity diy dna dope downtown dust dynamite earth easter ecology
education efficacy efficiency elk employment encouragement enforcement english enjoyment enthusiasm equality equipment equity erosion eternity
etiquette evasion eviction evidence evolution excitement existence exposure extinction fame fascination fatigue fauna feedback flexibility flora flour
flu foam fog food footage football freedom freestyle frost frustration fuel fun furniture fury gameplay gas gear genocide geography geometry ginger
glamour glory glue gold golf gore gossip grace grammar granite grass gravity grease greek grief grit guilt hail hair halloween ham handball harm
hatred hay haze health heat heaven heritage history homework honey hostility housing humanity humor humour hunger hydrogen hypocrisy ice infinity
information infrastructure ink instagram insulin intelligence internet intimacy involvement iq iron irony ivory jade jam jealousy jelly jewelry joy
juice june junk justice karma kindness knowledge korean labor labour latin laundry lava leadership leather legislation lemonade lettuce liberty
lightning linen liquor literacy literature litigation lore love loyalty luck luggage lumber lust machinery magic mail makeup management manga marble
march masculinity maturity max mayo mc meat media merchandise mercy midnight milk mischief misconduct mist mitigation mobility modernization monday
money moonlight moss motivation mud music mustard nature noon nylon offspring oil oppression optimization outrage outside oversight ownership oxygen
pa parole participation pasta pathology peace people pepper perfume persecution philosophy phosphate photography photoshop pity plasma poker police
pollution polo popcorn porcelain porn pottery precision presence pride procurement proficiency progress prominence proof prose psychology punctuation
radiation rage rain rainfall ransom recreation regeneration rehab relaxation repression research resentment resistance respect respiration retail
rhetoric rice rom roman rubbish rust safety sake salmon salt samurai sand satire satisfaction scenery science seafood seaweed security sex sexuality
shale shame shampoo shit shrimp silk silver slang smoke snow snowfall soap soda software soil sorrow soup spacecraft spam sperm spirituality
squid staff steam steel straw stuff stupidity sugar sun sweat swine symmetry sympathy tea terminology terror thanksgiving theology thirst throughput
thunder timber tin tobacco toothpaste toxicity traffic transportation trash treason trout trust tuna turbulence turmoil twilight underwear unity
upbringing usage uv vanity velvet vigor vinegar vinyl violence vis vocabulary vodka volatility water wax weather web wednesday weed wheat whiskey
whisky wholesale wilderness wisdom wit wool yarn yesterday yeast yen yoga'''
 .split(RegExp(r'\s'))
    .toSet();

/// Plurals in -es after o, and in -s after a ch that is read k.
const _oes = {
  'potato', 'tomato', 'hero', 'superhero', 'antihero', 'echo', 'veto', 'torpedo', 'tornado', 'volcano', 'mosquito', 'mango', 'embargo', 'domino', 'negro', //
  'buffalo', 'cargo',
};
const _hardCh = {'stomach', 'monarch', 'patriarch', 'matriarch', 'oligarch', 'epoch', 'eunuch', 'loch', 'tech', 'mech', 'biotech'};

/// The regular plural: songs, cities, buses, heroes; and policewomen.
String regularPlural(String w) {
  if (w.endsWith('woman')) return '${w.substring(0, w.length - 3)}men';
  if (RegExp(r'[^aeiou]y$').hasMatch(w)) return '${w.substring(0, w.length - 1)}ies';
  if (_oes.contains(w) || (RegExp(r'(s|x|z|ch|sh)$').hasMatch(w) && !_hardCh.contains(w))) return '${w}es';
  return '${w}s';
}

/// What a verb is after will: can has will be able to, and the other modals nothing.
String? _future(String w, String pos) {
  if (w == 'can') return 'will be able to';
  if (w == 'must') return 'will have to';
  return pos == '조동사' && !const {'be', 'do', 'have'}.contains(w) || const {'will', 'would', 'shall', 'should', 'may', 'might', 'could', 'ought'}.contains(w)
      ? null
      : 'will $w';
}

/// withhold is hold with a prefix: withheld.
final _prefix = RegExp(r'^(over|out|re|un|mis|under|with|fore|up|inter|pre|be|breast|proof|type|off|hand|ghost|brow|back|for)(.{3,})$');
List<String>? _compound(String w) {
  final m = _prefix.firstMatch(w);
  if (m == null || const {'reprove', 'relay'}.contains(w)) return null;
  final base = irregularVerbs[m[2]!];
  return base == null ? null : [for (final f in base) f.split('/').map((f) => '${m[1]}$f').join('/')];
}

/// The forms of [word], a dictionary form with its part of speech and Korean [meanings]. A regular past (loved) is
/// shown only when [baseOf], the dictionary's word a form belongs to, knows it.
List<EnForm> englishForms(String word, String pos, List<String> meanings, String? Function(String form) baseOf) {
  final asVerb = pos == '동사' || pos == '조동사' || meanings.take(2).any((m) => m.endsWith('다'));
  final out = <EnForm>[];
  String show(String s) => s.replaceAll('/', ', ');
  if (asVerb && word == 'lie') {
    out.addAll(_lie);
  } else if (asVerb) {
    final twice = '$word${word[word.length - 1]}ed';
    // embed: the dictionary knows only embedded
    final regular = baseOf(twice) == word && baseOf('${word}ed') != word ? twice : regularPast(word);
    final known = word != 'id' && (_regularToo.contains(word) || regular.split('/').any((f) => baseOf(f) == word));
    final past = irregularVerbs[word] ?? (known ? [regular] : (pos == '동사' ? _compound(word) : null) ?? const <String>[]);
    if (pos == '조동사' && past.length == 1) {
      out.add(('과거', show(past[0])));
    } else if (past.length == 1) {
      out.add(('과거·과거분사', show(past[0])));
    } else if (past.length == 2) {
      out.addAll([('과거', show(past[0])), ('과거분사', show(past[1]))]);
    }
  }
  if (_future(word, pos) case final f? when out.isNotEmpty || word == 'must') out.add(('미래', f));
  // a word that is a verb first (leave) has no plural to show
  if (pos != '동사' && pos != '조동사') {
    final plural = regularPlural(word);
    if (irregularPlurals[word] case final p?) {
      out.insert(0, ('복수', show(p[0])));
    } else if (pos == '명사' && !_uncounted.contains(word) && (!word.endsWith('ism') || const {'organism', 'mechanism', 'criticism'}.contains(word)) && (baseOf(plural) == word || word.endsWith('woman'))) {
      out.insert(0, ('복수', plural));
    }
  }
  return out;
}

/// One short vowel and a consonant double it: stop stopped. Of longer words only those with the stress at the end do.
final _short = RegExp(r'^([^aeiou]*|[^aeiou]*qu)[aeiouy][^aeiouwxy]$');
const _doubled = {
  'admit', 'commit', 'omit', 'permit', 'submit', 'transmit', 'emit', 'prefer', 'refer', 'transfer', 'confer', 'occur', 'incur', 'recur', 'regret', //
  'control', 'patrol', 'compel', 'expel', 'propel', 'rebel', 'equip', 'kidnap', 'program', 'handicap', 'overlap', 'unplug', 'unzip', 'format', 'entrap', 'abut', 'debar', 'unban', 'rebut', 'abet', 'allot', 'acquit', 'deter', 'infer', 'defer', 'concur', 'excel', 'repel', 'dispel',
};

/// Regular verbs whose past the dictionary lacks.
final _regularToo = '''
flunk fulfil mimic certify unplug sunbathe multitask defrost languish outlive prance dignify dehumanize humanize shoplift prejudge burgle gape unsettle salivate
frolic subsist slither exude protrude wheeze loiter reverberate resound brandish demystify economize refine partition rummage fondle iterate moisturize emanate elope
encroach outwit resize unmask eavesdrop envelop decompress monopolize dissociate reframe depreciate rewire strategize broil pollinate squawk reroute whiten heckle reignite
trudge defecate beckon hallucinate gargle disassociate redecorate regurgitate entrap unclog bulldoze decelerate ensnare jangle plod belch renege mope nuzzle moisten writhe
declutter exhort unfurl saunter clamber jostle sniffle croon cheapen hitchhike seethe pervade guzzle unbutton gurgle snog pulverize assail chortle warble sashay
yap gab fib swig jut sulk phish quibble lactate interconnect'''
    .split(RegExp(r'\s'))
    .toSet();
const _either = {'travel', 'cancel', 'model', 'label', 'level', 'fuel', 'signal', 'marvel', 'counsel', 'quarrel', 'worship'};

/// The regular past: loved, cried, stopped, walked; both spellings where both are in use (traveled, travelled).
String regularPast(String w) {
  if (w.endsWith('e')) return '${w}d';
  if (RegExp(r'[^aeiou]y$').hasMatch(w)) return '${w.substring(0, w.length - 1)}ied';
  if (w.endsWith('ic')) return '${w}ked';
  final twice = '$w${w[w.length - 1]}ed';
  if (_either.contains(w)) return '${w}ed/$twice';
  return w.length > 2 && (_short.hasMatch(w) || _doubled.contains(w)) ? twice : '${w}ed';
}
