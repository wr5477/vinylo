/// Finds a Spanish meaning (rendirse, echar de menos, hermoso) in a Spanish translation, whatever form it
/// takes there: me rindo, te echo mucho de menos, hermosas. For the cards of words whose meanings are
/// Spanish (English -> Spanish, QA #129); Korean meanings have koreanMeaningIn.
library;

/// Whether [meaning] shows up in [translation]; a "," parts near-synonyms, any of which will do.
bool spanishMeaningIn(String meaning, String translation) => spanishMeaningSpan(meaning, translation) != null;

/// Where [translation] says [meaning], from its first word to its last, as (start, end).
(int, int)? spanishMeaningSpan(String meaning, String translation) {
  final words = [
    for (final m in _token.allMatches(translation)) (text: _plain(m[0]!), start: m.start, end: m.end),
  ];
  if (words.isEmpty) return null;
  for (final part in meaning.replaceAll(_note, ' ').split(RegExp(r'[,;/]|\.{3}|…'))) {
    final all = [for (final m in _token.allMatches(part)) _plain(m[0]!)];
    if (all.isEmpty) continue;
    // "ir a" (gonna): voy a cantar
    final future = all.length == 2 && all.first == 'ir' && all.last == 'a';
    // The words that tell: "estar cerca de" is found by cerca, "por qué" only as it is written.
    var want = future ? all : [for (final w in all) if (!_small.contains(w)) w];
    if (!future && want.length > 1 && const {'ser', 'estar', 'estarse'}.contains(want.first)) want = want.sublist(1);
    final exact = want.isEmpty;
    if (exact) want = all;
    for (var i = 0; i < words.length; i++) {
      if (!future && const {'ir', 'irse'}.contains(want.first) && _isFuture([for (final w in words) w.text], i)) continue;
      if (!_meets(want.first, words[i].text)) continue;
      var at = i, ok = true;
      for (final w in want.skip(1)) {
        var j = at + 1;
        final last = at + 1 + (exact || future ? 0 : _gap);
        while (j < words.length && j <= last && !_meets(w, words[j].text)) {
          j++;
        }
        if (j >= words.length || j > last) {
          ok = false;
          break;
        }
        at = j;
      }
      if (ok) return (words[i].start, words[at].end);
    }
  }
  return null;
}

/// Words that may stand between two of a meaning: "te echo mucho de menos".
const _gap = 3;
final _note = RegExp(r'\([^)]*\)');
final _token = RegExp(r'\p{L}+', unicode: true);

/// Words of a meaning that say nothing next to the rest of it.
const _small = {
  'a', 'al', 'de', 'del', 'en', 'con', 'por', 'para', 'el', 'la', 'los', 'las', 'lo', 'un', 'una', 'que', 'y', 'o', 'se', 'su', 'sus', 'le', //
  'algo', 'alguien', 'uno',
};

const _accents = {'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u', 'ü': 'u'};
String _plain(String s) => s.toLowerCase().replaceAllMapped(RegExp('[áéíóúü]'), (m) => _accents[m[0]]!);

/// "voy a cantar" is the future, not a way of saying go.
bool _isFuture(List<String> words, int i) => i + 2 < words.length && words[i + 1] == 'a' && RegExp(r'[aei]r(me|te|se|nos|lo|la|los|las|le|les){0,2}$').hasMatch(words[i + 2]);

/// Whether [said], a word of the translation, is a form of [want], a word of the meaning; both plain.
bool _meets(String want, String said) {
  if (want == said) return true;
  if (_short[said] == want) return true;
  if (_nounForms(want).contains(said)) return true;
  // rendirse, romperle (el corazon a alguien)
  final verb = _withPronoun.firstMatch(want)?[1] ?? want;
  if (!_infinitive.hasMatch(verb)) return false;
  final forms = _verbForms(verb);
  if (forms.contains(said)) return true;
  // besarte, damelo, besandome
  final m = _clitics.firstMatch(said);
  if (m == null) return false;
  for (final stem in {m[1]!, m[1]! + m[2]!}) {
    if (stem.length < 2) continue;
    if (stem == verb || stem.endsWith('ndo') && forms.contains(stem) || _commands(verb).contains(stem)) return true;
  }
  return false;
}

final _infinitive = RegExp(r'^[a-zñ]*[aei]r$');
final _withPronoun = RegExp(r'^([a-zñ]*[aei]r)(?:se|le|les|lo|la|los|las|me|te|nos)$');
final _clitics = RegExp(r'^(.{2,}?)((?:me|te|se|nos|os)?)(?:me|te|se|nos|os|lo|la|los|las|le|les)$');

/// Forms said before a noun, and other short ones.
const _short = {
  'buen': 'bueno', 'gran': 'grande', 'mal': 'malo', 'primer': 'primero', 'tercer': 'tercero', 'algun': 'alguno', 'ningun': 'ninguno', 'cualquier': 'cualquiera', //
  'tan': 'tanto', 'cien': 'ciento', 'san': 'santo',
};

/// Pairs that differ in more than gender: a caso is no casa.
const _apart = {
  'cas', 'puert', 'libr', 'plat', 'cuent', 'punt', 'mod', 'rat', 'suel', 'pat', 'band', 'carg', 'cop', 'foc', 'marc', 'pas', 'pes', 'ram', 'rest', 'trat', 'vel', 'barr', 'cer', //
  'cost', 'cub', 'lom', 'mang', 'pal', 'set', 'tall', 'tir', 'vist', 'gir', 'fond', 'lad', 'minut', 'past', 'poz', 'tin', 'pel', 'cap', 'cint', 'par', 'com', 'car', 'son', 'pic', 'bot',
  'bals', 'bol', 'cod', 'fos', 'gorr', 'manzan', 'naranj', 'part', 'pim', 'rop', 'tont', 'cos', 'nad', 'hor', 'otr', 'sol', 'tod',
};

final _nouns = <String, Set<String>>{};

/// The word in the plural and the other gender: hermosa, hermosos; luces; besitos.
Set<String> _nounForms(String w) => _nouns[w] ??= () {
      final out = <String>{};
      void add(String s) {
        out.add(s);
        out.add(RegExp(r'[aeiou]$').hasMatch(s) ? '${s}s' : (s.endsWith('z') ? '${s.substring(0, s.length - 1)}ces' : '${s}es'));
        // the meaning itself in the plural (gafas, hojuelas)
        if (s.endsWith('s') && s.length > 4) out.add(s.substring(0, s.length - 1));
      }

      add(w);
      if (w.length > 3 && RegExp(r'[oa]$').hasMatch(w)) {
        final stem = w.substring(0, w.length - 1);
        // solo and sola, todo and toda, otro and otra are one word each
        if (!_apart.contains(stem) || const {'sol', 'tod', 'otr', 'tont'}.contains(stem)) add('$stem${w.endsWith('o') ? 'a' : 'o'}');
        final soft = stem.endsWith('c') ? '${stem.substring(0, stem.length - 1)}qu' : (stem.endsWith('g') ? '${stem}u' : stem);
        for (final e in ['ito', 'ita', 'itos', 'itas']) {
          out.add('$soft$e');
        }
      } else if (RegExp(r'(or|on|es|an|in)$').hasMatch(w) && w.length > 4) {
        add('${w}a'); // cantador -> cantadora, ingles -> inglesa
      }
      return out;
    }();

/// Verbs others are made from: sostener, deshacer, componer.
const _families = {'poner', 'tener', 'venir', 'hacer', 'decir', 'traer'};

final _verbs = <String, Set<String>>{};

const _arEnds = 'o as a amos ais an e aste asteis aron aba abas abamos abais aban es emos eis en ad ando ado ada ados adas '
    'ara aras aramos arais aran ase ases asemos asen';
const _erEnds = 'o es e emos eis en i iste io imos isteis ieron ia ias iamos iais ian a as amos ais an ed id iendo ido ida idos idas is '
    'iera ieras ieramos ierais ieran iese ieses iesen yo yeron yendo yera yeras yeran';
// tuve, dije: their past has endings of its own
const _pastEnds = 'e iste o imos isteis ieron eron iera ieras ieramos ieran era eras eramos eran';
const _laterEnds = 'e as a emos eis an ia ias iamos iais ian';

/// Every form of the verb, and some that aren't: an unreal form is in no translation.
Set<String> _verbForms(String verb) => _verbs[verb] ??= () {
      final out = {verb, for (final e in _laterEnds.split(' ')) '$verb$e'};
      // descubrir as cubrir, devolver as volver
      final key = _irregular.keys.where((k) => verb == k || verb.endsWith(k) && _families.contains(k)).firstOrNull;
      if (key != null) {
        final before = verb.substring(0, verb.length - key.length);
        for (final f in _irregular[key]!.split(' ')) {
          if (f.endsWith('+')) {
            out.addAll([for (final e in _pastEnds.split(' ')) '$before${f.substring(0, f.length - 1)}$e']);
          } else if (f.endsWith('=')) {
            out.addAll([for (final e in _laterEnds.split(' ')) '$before${f.substring(0, f.length - 1)}$e']);
          } else {
            out.add('$before$f');
          }
        }
      }
      for (final MapEntry(key: k, value: f) in _participles.entries) {
        if (verb.endsWith(k)) {
          final s = '${verb.substring(0, verb.length - k.length)}${f.substring(0, f.length - 1)}';
          out.addAll(['${s}o', '${s}a', '${s}os', '${s}as']);
        }
      }
      final stem = verb.substring(0, verb.length - 2);
      if (stem.length < 2) return out;
      final ar = verb.endsWith('ar');
      for (final s in _stems(stem, verb)) {
        for (final e in (ar ? _arEnds : _erEnds).split(' ')) {
          out.add('$s$e');
        }
      }
      return out;
    }();

/// The stem as it changes: pierd-, pid-, duerm-, busqu-, conozc-.
Set<String> _stems(String stem, String verb) {
  final out = {stem};
  final at = stem.lastIndexOf(RegExp('[aeiou]'));
  // the u of qu and gu is no vowel
  if (at >= 0) {
    final a = stem.substring(0, at), b = stem.substring(at + 1);
    for (final v in switch (stem[at]) { 'e' => ['ie', if (verb.endsWith('ir')) 'i'], 'o' => ['ue', if (verb.endsWith('ir')) 'u'], 'u' when verb == 'jugar' => ['ue'], 'i' when verb.endsWith('quirir') => ['ie'], _ => const <String>[] }) {
      out.add('$a$v$b');
    }
  }
  for (final s in [...out]) {
    String cut(int n) => s.substring(0, s.length - n);
    if (verb.endsWith('ar')) {
      if (s.endsWith('c')) out.add('${cut(1)}qu');
      if (s.endsWith('g')) out.add('${s}u');
      if (s.endsWith('z')) out.add('${cut(1)}c');
    } else {
      if (s.endsWith('c')) out.addAll(['${cut(1)}zc', '${cut(1)}z', if (verb.endsWith('ducir')) '${cut(1)}j']);
      if (s.endsWith('gu')) out.add(cut(1));
      if (s.endsWith('g')) out.add('${cut(1)}j');
      if (s.endsWith('u') && !s.endsWith('gu') && !s.endsWith('qu')) out.add('${s}y');
      if (s.endsWith('l') || s.endsWith('n')) out.add('${s}g'); // salgo, pongo
    }
  }
  if (verb.endsWith('ducir')) out.addAll(['${stem.substring(0, stem.length - 1)}jer', '${stem.substring(0, stem.length - 1)}j']);
  return out;
}

/// What pronouns are written onto besides the infinitive and -ndo: da(me), di(me), bese(me).
Set<String> _commands(String verb) {
  final irregular = const {
    'dar': 'da den', 'decir': 'di diga digan', 'hacer': 'haz haga hagan', 'ir': 've vaya vamo', 'poner': 'pon ponga pongan', 'tener': 'ten tenga', 'venir': 'ven venga', 'ver': 've vea', //
    'salir': 'sal', 'ser': 'se', 'oir': 'oye oiga',
  }[verb];
  if (irregular != null) return irregular.split(' ').toSet();
  // sosten(me), devuelve(me)
  for (final k in _families) {
    if (verb.endsWith(k)) return {for (final c in _commands(k)) '${verb.substring(0, verb.length - k.length)}$c', ..._regularCommands(verb)};
  }
  return _regularCommands(verb);
}

Set<String> _regularCommands(String verb) {
  final stem = verb.substring(0, verb.length - 2);
  if (stem.length < 2) return const {};
  return {for (final s in _stems(stem, verb)) for (final e in const ['a', 'e', 'an', 'en', 'emo', 'amo', 'ad']) '$s$e'};
}

/// "tuv+" takes the endings of a past of its own, "tendr=" those of the future.
const _irregular = {
  'ser': 'soy eres es somos sois son era eras eramos erais eran fui fuiste fue fuimos fuisteis fueron fuera fueras fueran sea seas seamos sean sido siendo se',
  'estar': 'estoy estas esta estamos estais estan estuv+ este estes esten estando estado estaba estabas estabamos estaban',
  'ir': 'voy vas va vamos vais van iba ibas ibamos iban fui fuiste fue fuimos fueron fuera fueras fueran vaya vayas vayamos vayan ido yendo ve vete vamonos vayanse',
  'dar': 'doy das da damos dais dan di diste dio dimos dieron diera dieras dieran de des den demos dado dada dados dadas dando daba dabas dabamos daban',
  'ver': 'veo ves ve vemos veis ven vi viste vio vimos vieron viera vieras vieran vea veas veamos vean veia veias veiamos veian visto vista vistos vistas viendo',
  'haber': 'he has ha hemos han hay habia habias habiamos habian hub+ haya hayas hayamos hayan habr= habido habiendo',
  'tener': 'tengo tienes tiene tenemos tienen tuv+ tenga tengas tengamos tengan tendr= ten',
  'venir': 'vengo vienes viene venimos vienen vin+ venga vengas vengamos vengan vendr= ven viniendo',
  'poder': 'puedo puedes puede podemos pueden pud+ podr= pudiendo',
  'querer': 'quiero quieres quiere queremos quieren quis+ querr=',
  'poner': 'pongo pus+ pondr= ponga pongas pongamos pongan pon puesto puesta puestos puestas',
  'hacer': 'hago hic+ hizo har= haga hagas hagamos hagan haz hecho hecha hechos hechas',
  'decir': 'digo dices dice decimos dicen dij+ dir= diga digas digamos digan di dicho dicha dichos dichas diciendo',
  'saber': 'se sup+ sabr= sepa sepas sepamos sepan',
  'caber': 'quepo cup+ cabr= quepa',
  'salir': 'salgo salga salgas salgan saldr= sal',
  'traer': 'traigo traj+ traiga traigas traigan trayendo',
  'caer': 'caigo caiga caigas caigan cayendo cayo cayeron',
  'oir': 'oigo oyes oye oimos oyen oiga oigas oigan oyendo oyo oyeron oido oi oiste',
  'andar': 'anduv+',
  'reir': 'rio ries rie reimos rien ria rias rian riendo riera',
  'sonreir': 'sonrio sonries sonrie sonreimos sonrien sonria sonrias sonrian sonriendo',
  'oler': 'huelo hueles huele huelen huela',
  'morir': 'muerto muerta muertos muertas', 'romper': 'roto rota rotos rotas', 'valer': 'valdr=',
};

const _participles = {'escribir': 'escrito', 'abrir': 'abierto', 'cubrir': 'cubierto', 'volver': 'vuelto', 'solver': 'suelto', 'freir': 'frito', 'imprimir': 'impreso'};
