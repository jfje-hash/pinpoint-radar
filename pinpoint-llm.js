/*
 * 핀포인트 홈 LLM · 폰 안 추론 엔진 (외부 라이브러리 없이 직접 구현)
 *
 * 모델 파일(pinpoint-llm.bin)을 읽어서
 *   BPE 토큰화 → 트랜스포머 계산(KV 캐시) → 문법 제약 디코딩(행동) → 대답 생성
 * 인터넷 없이 폰 안에서만 돌아간다.
 *
 * 사용:
 *   const lm = await PinpointLM.load('pinpoint-llm.bin');
 *   const r = lm.run('조명0 커튼100 낮', '너무 어두워');
 *   r.program  'curtain(100)'                  실행할 행동
 *   r.say      '낮이라 커튼을 열어 햇빛을 들일게요'   모델이 만든 대답
 *   r.conf     0.97                            이 해석일 확률(확신도)
 *   r.userAtt  [{text:' 너무', w:0.31}, ...]    행동을 고를 때 사용자 말의 어디를 봤는지
 *   r.alts     [{program:'curtain', p:0.97}, …] 첫 행동 후보들
 *   r.tooLong  true면 말이 너무 길어서 계산하지 않았다(program은 빈 글자)
 *   r.unknown  알아들을 수 없는 말이라 모델에 넣지 않았으면 그 이유('noise', 'repeat' …)
 *   r.suspicious 평소와 다른 행동이면 그 이유(학습 때 본 적 없는 꼴, 조명·커튼 얘기가 없는데 움직임 등 · 화면은 실행 전에 되묻는다)
 *
 * run()은 어떤 글자를 넣어도 예외를 던지지 않는다(시뮬레이션 수만 번으로 확인).
 */
(function (root) {
  'use strict';
  const SPECIALS = ['<|pad|>', '<|bos|>', '<|eos|>', '<|state|>', '<|user|>', '<|act|>', '<|say|>'];
  const NS = SPECIALS.length, BOS = 1, EOS = 2, STATE = 3, USER = 4, ACT = 5, SAY = 6;
  const PRE = / ?[가-힣ㄱ-ㅎㅏ-ㅣ]+| ?[A-Za-z]+|[0-9]| ?[^\s가-힣ㄱ-ㅎㅏ-ㅣA-Za-z0-9]+|\s+(?!\S)|\s+/gu;
  const SPECIAL_SPLIT = /(<\|pad\|>|<\|bos\|>|<\|eos\|>|<\|state\|>|<\|user\|>|<\|act\|>|<\|say\|>)/;
  const PROG_CHARS = /^[a-z()+\-0-9 ]+$/;
  const TODS = ['아침', '낮', '저녁', '밤'];
  const MAX_USER_CHARS = 200;          // 이보다 긴 말은 계산하지 않고 짧게 말해 달라고 한다(화면이 멈추지 않게)
  const TOO_LONG_SAY = '말이 너무 길어요. 짧게 한 번에 하나씩 말해 주세요';
  const UNKNOWN_SAY = '무슨 말인지 잘 모르겠어요. 예: ‘불 켜 줘’, ‘커튼 반만 열어 줘’';
  // 알아들을 수 있는 글자: 한글 음절·영문·숫자·흔한 문장 부호(이모지·외국 글자·자모만 잔뜩 있는 말은 모델에 넣지 않는다)
  const PLAIN_CHAR = /[가-힣ㄱ-ㅎㅏ-ㅣA-Za-z0-9 .,!?~%()+:;'"\u2026\u00b7\-]/;   // 자모(ㅋㅋ·ㅠㅠ)도 보통 글자로 본다
  const KNOWN_LATIN = /(^|[^A-Za-z])(led|tv)(?=$|[^A-Za-z])/i;
  // 규칙 안전망: 모델이 거절하지 않았어도 이런 기기 이름이 들리면 실행하기 전에 한 번 더 막는다
  const DANGER_RE = /(가스|전자 ?레인지|전기 ?레인지|하이라이트|오븐|인덕션|히터|온풍기|난로|스토브|라디에이터|전기 ?장판|전기 ?매트|온수 ?매트|다리미|도어 ?락|현관|대문|잠금 ?장치|자물쇠|금고|보일러|토스터|에어 ?프라이어|전기 ?그릴|밥솥|전기 ?포트|커피 ?포트|주전자|헤어 ?드라이|고데기|멀티 ?탭|콘센트|차단기|두꺼비집|난방)/;
  const OTHER_RE = /(에어 ?컨|선풍기|서큘레이터|환풍기|티비|tv|텔레비전|모니터|프로젝터|라디오|오디오|스피커|세탁기|건조기|식기 ?세척기|냉장고|냉동고|정수기|청소기|가습기|제습기|공기 ?청정기|비데|컴퓨터|노트북|프린터|공유기|와이파이|셋톱 ?박스|게임기|안마 ?의자|충전기|창문(?! ?(?:커[튼텐]|가리개|블라인드))|(?:^|[^가-힣])창(?! ?(?:커[튼텐]|가리개|블라인드))(?=$|[^가-힣]|[을이은도만좀])|방충망|셔터|베란다|에어 ?드레서|스타일러|의류 ?관리기|사운드 ?바|와인 ?셀러|칫솔|면도기|커피 ?(?:머신|메이커)|음식물 ?처리기|엘리베이터|자동차|폰|화면|촛불|향초|캔들|손전등|플래시|랜턴|온도)/i;
  // 조명·커튼 이야기인지(위험·미연결 기기 이름만 있고 이런 말이 없으면 모델이 낸 조명·커튼 행동은 지어낸 것으로 본다)
  const LC_RE = /(불(?![안편만])|조명|전등|등불|램프|라이트|엘이디|led|무드등|스탠드|형광등|실내등|천장등|밝기|밝게|밝혀|밝히|어둡게|환하게|커튼|커텐|블라인드|롤스크린|버티컬|가리개|암막|등(?=$|[^가-힣]|[을이은도만좀켜꺼끄키]))/i;
  // 조명·커튼을 바라는 말인지 알아볼 단서: 학습 데이터에서 조명·커튼 이름 없이도 조명·커튼을 움직이던 말들(어두워·영화·잘 거야 …)
  const INTENT_RE = /(어두|어둡|컴컴|깜깜|캄캄|침침|안 ?보여|잘 ?안 ?보|눈부|눈이 ?부|부셔|부시|눈 ?아|눈이 ?아|눈이 ?시|밝아|밝네|밝은|밝다|환하|환해|쨍|빛|햇살|해 ?들|해가|밖|바깥|사생활|게임|요가|스트레칭|명상|운동|집에 ?왔|다녀왔|들어왔|도착|나 ?왔|귀가|낮잠|눈 ?좀 ?붙|잠(?![가그금궈])|잘 ?거|잘게|잘래|잘까|잘 ?건|자야|자려|자자|자러|자고|잤|취침|졸려|졸리|굿나잇|잘 ?자|굿모닝|아침|기상|일어|식사|밥 ?먹|먹을|먹자|먹어|점심|저녁|청소|환기|손님|친구|영화|넷플릭스|드라마|유튜브|외출|나갈|나간|나가|다녀올|나갔|독서|책|공부|숙제|과제|작업|코딩|집중|회사|학교|출근|은은|분위기|감성|아늑|로맨틱|무드)/;
  // 동사만 있는 짧은 명령(‘켜 줘’, ‘2시간 뒤에 꺼’, ‘50%로 해 줘’)에 들어가도 되는 낱말: 군말·때·숫자·조사, 그리고 조명·커튼 동사
  const FILLER_WORD = /^(핀포인트야?|야|저기|저|있잖아|음|어|아|자|이제|근데|그럼|그리고|혹시|빨리|얼른|지금|당장|다시|그냥|좀|조금|약간|살짝|많이|더|훨씬|확|다|전부|완전히|끝까지|반쯤|반만|제발|부탁해|부탁인데|수|있어|있니|있을까|있나요|요|[0-9].*|(한|두|세|네|다섯|여섯|일곱|여덟|아홉|열)|(초|분|시간)(뒤에?|후에?|있다가?|지나서|지나면)?|뒤에?|후에?|있다가?|이따가?|지나서|지나면|[일이삼사오육칠팔구십백영]+(퍼센트|프로|퍼)?(로|으로|까지|만)?|(퍼센트|프로|퍼)(로|으로|까지|만)?|로|으로|까지|만|에|을|를)$/;
  const VERB_WORD = /^(켜|꺼|끄|키|열|닫|올려|올리|내려|내리|낮춰|낮추|높여|높이|줄여|줄이|약하|세게|강하|맞춰|맞추|조절|조정|걷|쳐|치|해|줘|주|줄|놔|둬|두|봐|버려|버리)/;
  // 기기 이름 대신 하는 일로 말한 것(‘빨래 돌려 줘’) → 그 일을 하는 기기와 종류
  const TASK_RE = /(빨래|설거지|밥 ?(?:해|지어|안쳐)|냉방|시동|알람)/;
  const TASK_DEV = [[/^빨래/, 'other', '세탁기'], [/^설거지/, 'other', '식기세척기'], [/^밥/, 'danger', '밥솥'], [/^냉방/, 'other', '에어컨'],
    [/^시동/, 'other', '자동차'], [/^알람/, 'other', '알람']];
  const now = () => (typeof performance !== 'undefined' ? performance.now() : Date.now());

  // ---------- 행동 문법: 올 수 있는 행동 문자열 전부와 그 앞부분 ----------
  const ACTIONS = new Set(), PREFIX = new Set();
  (function () {
    const a = ['light(on)'];
    for (let n = 0; n <= 100; n++) a.push('light(' + n + ')', 'curtain(' + n + ')');
    for (const s of ['+', '-']) for (let n = 1; n <= 100; n++) a.push('light(' + s + n + ')', 'curtain(' + s + n + ')');
    for (const u of ['s', 'm', 'h']) for (let n = 1; n < 1000; n++) a.push('wait(' + n + u + ')');
    a.push('stop()', 'status()', 'cancel()', 'none()', 'ask()', 'auto(on)', 'auto(off)', 'auto(away)', 'auto(dark)',
      'refuse(danger)', 'refuse(unsupported)', 'call(phone)', 'call(kakao)', 'call(telegram)');   // call: 4차에 추가한 전화 걸기
    for (const x of a) { ACTIONS.add(x); for (let i = 1; i <= x.length; i++) PREFIX.add(x.slice(0, i)); }
  })();
  const MAX_ACTIONS = 8;
  function validPrefix(s) {
    if (s[0] === ' ' || s.indexOf('  ') >= 0) return false;
    const parts = s.split(' ');
    if (parts.length > MAX_ACTIONS) return false;
    for (let i = 0; i < parts.length - 1; i++) if (!ACTIONS.has(parts[i])) return false;
    const last = parts[parts.length - 1];
    return last === '' || PREFIX.has(last);
  }
  function completeProgram(s) { return typeof s === 'string' && s.length > 0 && s.split(' ').every(a => ACTIONS.has(a)); }

  // ---------- 글자 다듬기(파이썬 tokenizer.normalize와 똑같이) ----------
  // 짝 없는 서로게이트(깨진 글자)는 U+FFFD로, 보이지 않는 글자는 지우고, 여러 종류의 공백은 한 칸으로
  function wellFormed(s) {
    let out = '';
    for (let i = 0; i < s.length; i++) {
      const c = s.charCodeAt(i);
      if (c >= 0xD800 && c <= 0xDBFF) {
        const d = s.charCodeAt(i + 1);
        if (d >= 0xDC00 && d <= 0xDFFF) { out += s[i] + s[i + 1]; i++; } else out += '\uFFFD';
      } else if (c >= 0xDC00 && c <= 0xDFFF) out += '\uFFFD';
      else out += s[i];
    }
    return out;
  }
  const INVISIBLE = /[\u0000-\u0008\u000e-\u001b\u007f-\u0084\u0086-\u009f\u00ad\u200b-\u200f\u202a-\u202e\u2060-\u2064\u206a-\u206f\ufeff\ufff9-\ufffb]/g;
  const SPACES = /[\t\n\v\f\r \u001c-\u001f\u0085\u00a0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000]+/g;
  const normalize = t => wellFormed(String(t)).replace(INVISIBLE, '').normalize('NFC').replace(SPACES, ' ').trim();
  const enc = new TextEncoder(), dec = new TextDecoder('utf-8'), strictDec = new TextDecoder('utf-8', { fatal: true });

  // 상황 글자 "조명80 커튼0 밤"을 늘 같은 꼴로(숫자는 0~100 정수, 시간대는 네 가지 중 하나)
  function cleanState(state) {
    const s = normalize(state == null ? '' : state);
    const num = re => { const m = s.match(re); const v = m ? Number(m[1]) : 0; return Number.isFinite(v) ? Math.max(0, Math.min(100, Math.round(v))) : 0; };
    const tod = TODS.find(t => s.indexOf(t) >= 0) || '낮';
    return `조명${num(/조명\s*(-?[0-9]+(?:\.[0-9]+)?)/)} 커튼${num(/커튼\s*(-?[0-9]+(?:\.[0-9]+)?)/)} ${tod}`;
  }

  function mv(out, W, x, rows, cols) {   // out = W·x  (W는 [rows][cols])
    for (let r = 0, o = 0; r < rows; r++, o += cols) {
      let s = 0;
      for (let j = 0; j < cols; j++) s += W[o + j] * x[j];
      out[r] = s;
    }
  }

  class PinpointLM {
    static async load(url) {
      let res;
      try { res = await fetch(url); } catch (e) { throw new Error('모델 파일을 받지 못했어요(' + (e && e.message || e) + ')'); }
      if (!res.ok) throw new Error('모델 파일을 읽지 못했어요(' + res.status + ')');
      return new PinpointLM(await res.arrayBuffer());
    }

    constructor(buf) {
      if (!(buf instanceof ArrayBuffer) || buf.byteLength < 16) throw new Error('모델 파일이 비어 있거나 잘렸어요');
      const dv = new DataView(buf);
      const magic = String.fromCharCode(dv.getUint8(0), dv.getUint8(1), dv.getUint8(2), dv.getUint8(3));
      if (magic !== 'PPLM') throw new Error('핀포인트 모델 파일이 아니에요');
      const hlen = dv.getUint32(8, true);
      if (12 + hlen > buf.byteLength) throw new Error('모델 파일이 잘렸어요(다시 받아 주세요)');
      let H;
      try { H = JSON.parse(dec.decode(new Uint8Array(buf, 12, hlen))); } catch (e) { throw new Error('모델 파일 머리말이 깨졌어요'); }
      const base = 12 + hlen;
      this.cfg = Object.assign({}, H.config);
      this.meta = H.meta || {};
      const c = this.cfg;
      c.hd = c.d / c.n_head;
      this.bytes = buf.byteLength;
      // 가중치: int8 → 실수로 펴기
      this.W = {};
      for (const t of H.tensors) {
        const n = t.shape.reduce((a, b) => a * b, 1);
        const end = t.type === 'f32' ? base + t.offset + 4 * n : Math.max(base + t.offset + n, base + t.scale_offset + 4 * t.shape[0]);
        if (end > buf.byteLength) throw new Error('모델 파일이 잘렸어요(다시 받아 주세요)');
        if (t.type === 'f32') {
          this.W[t.name] = new Float32Array(buf.slice(base + t.offset, base + t.offset + 4 * n));
        } else {
          const rows = t.shape[0], cols = t.shape[1];
          const sc = new Float32Array(buf.slice(base + t.scale_offset, base + t.scale_offset + 4 * rows));
          const q = new Int8Array(buf, base + t.offset, n);
          const w = new Float32Array(n);
          for (let r = 0; r < rows; r++) { const s = sc[r], o = r * cols; for (let j = 0; j < cols; j++) w[o + j] = q[o + j] * s; }
          this.W[t.name] = w;
        }
      }
      // 토크나이저(BPE)
      this.rank = new Map();
      const pieces = SPECIALS.map(s => enc.encode(s));
      for (let b = 0; b < 256; b++) pieces.push(new Uint8Array([b]));
      H.merges.forEach((m, i) => {
        this.rank.set(m[0] * 65536 + m[1], i);
        const pa = pieces[m[0]], pb = pieces[m[1]], u = new Uint8Array(pa.length + pb.length);
        u.set(pa); u.set(pb, pa.length); pieces.push(u);
      });
      this.pieces = pieces;
      this.V = pieces.length;
      this.tstr = pieces.map(p => dec.decode(p));
      this.progTokens = [];
      for (let i = NS; i < this.V; i++) if (PROG_CHARS.test(this.tstr[i])) this.progTokens.push(i);
      this.chunkCache = new Map();
      // RoPE(위치 회전) 표
      const hd = c.hd, half = hd / 2, L = c.max_len;
      this.cos = new Float32Array(L * hd);
      this.sin = new Float32Array(L * hd);
      for (let p = 0; p < L; p++) for (let i = 0; i < half; i++) {
        const a = p * Math.pow(c.rope_theta, -2 * i / hd);
        this.cos[p * hd + i] = this.cos[p * hd + i + half] = Math.cos(a);
        this.sin[p * hd + i] = this.sin[p * hd + i + half] = Math.sin(a);
      }
      // 계산용 버퍼(한 번만 만들어 재사용)
      const d = c.d, f = c.ffn;
      this.Kc = new Float32Array(c.n_layer * L * d);
      this.Vc = new Float32Array(c.n_layer * L * d);
      this.x = new Float32Array(d); this.h = new Float32Array(d); this.q = new Float32Array(d); this.k = new Float32Array(d);
      this.v = new Float32Array(d); this.o = new Float32Array(d); this.t = new Float32Array(d);
      this.u = new Float32Array(f); this.g = new Float32Array(f);
      this.sc = new Float32Array(L); this.att = new Float32Array(L); this.logits = new Float32Array(this.V);
      this.pos = 0;
    }

    get params() { return this.meta.params || 0; }

    // ---------- 토큰화 ----------
    chunkIds(bytes, key) {
      const hit = this.chunkCache.get(key);
      if (hit) return hit;
      let sym = Array.from(bytes, b => NS + b);
      while (sym.length > 1) {
        let best = -1, at = -1;
        for (let i = 0; i < sym.length - 1; i++) {
          const r = this.rank.get(sym[i] * 65536 + sym[i + 1]);
          if (r !== undefined && (best < 0 || r < best)) { best = r; at = i; }
        }
        if (best < 0) break;
        sym.splice(at, 2, NS + 256 + best);
      }
      if (this.chunkCache.size < 20000) this.chunkCache.set(key, sym);
      return sym;
    }

    // 보통 글자만 토큰으로(사용자가 '<|act|>' 같은 글자를 쳐도 특수 토큰이 되지 않는다)
    encodePlain(text) {
      const ids = [];
      const chunks = normalize(text).match(PRE) || [];
      for (const ch of chunks) for (const id of this.chunkIds(enc.encode(ch), ch)) ids.push(id);
      return ids;
    }

    // 특수 토큰 글자('<|act|>' 등)를 특수 토큰으로 읽는 토큰화(학습 데이터 꼴의 글자용)
    encode(text) {
      const ids = [];
      for (const part of String(text).split(SPECIAL_SPLIT)) {
        if (!part) continue;
        const sp = SPECIALS.indexOf(part);
        if (sp >= 0) { ids.push(sp); continue; }
        for (const id of this.encodePlain(part)) ids.push(id);
      }
      return ids;
    }

    decode(ids) {
      let n = 0;
      for (const i of ids) n += this.pieces[i].length;
      const out = new Uint8Array(n);
      let o = 0;
      for (const i of ids) { out.set(this.pieces[i], o); o += this.pieces[i].length; }
      return dec.decode(out);
    }

    // ---------- 트랜스포머: 토큰 하나 넣기 ----------
    rms(out, x, g) {
      const d = x.length;
      let s = 0;
      for (let i = 0; i < d; i++) s += x[i] * x[i];
      const r = 1 / Math.sqrt(s / d + this.cfg.eps);
      for (let i = 0; i < d; i++) out[i] = x[i] * r * g[i];
    }

    feed(id, wantLogits, wantAtt) {
      const c = this.cfg, d = c.d, H = c.n_head, hd = c.hd, half = hd / 2, f = c.ffn, L = c.max_len, pos = this.pos;
      if (pos >= L) throw new Error('문맥 길이를 넘었어요');   // run()이 미리 막아서 여기까지 오지 않는다
      const W = this.W, x = this.x, h = this.h, q = this.q, k = this.k, v = this.v, o = this.o, t = this.t, u = this.u, g = this.g;
      const emb = W.emb;
      for (let i = 0; i < d; i++) x[i] = emb[id * d + i];
      const rp = pos * hd, scale = 1 / Math.sqrt(hd);
      for (let l = 0; l < c.n_layer; l++) {
        this.rms(h, x, W[l + '.n1']);
        mv(q, W[l + '.wq'], h, d, d);
        mv(k, W[l + '.wk'], h, d, d);
        mv(v, W[l + '.wv'], h, d, d);
        for (let hh = 0; hh < H; hh++) {          // RoPE: [a, b] → [a·cos − b·sin, b·cos + a·sin]
          const b = hh * hd;
          for (let i = 0; i < half; i++) {
            const cs = this.cos[rp + i], sn = this.sin[rp + i];
            const q1 = q[b + i], q2 = q[b + i + half], k1 = k[b + i], k2 = k[b + i + half];
            q[b + i] = q1 * cs - q2 * sn; q[b + i + half] = q2 * cs + q1 * sn;
            k[b + i] = k1 * cs - k2 * sn; k[b + i + half] = k2 * cs + k1 * sn;
          }
        }
        const lb = l * L * d;
        this.Kc.set(k, lb + pos * d);
        this.Vc.set(v, lb + pos * d);
        const keepAtt = wantAtt && l === c.n_layer - 1;
        for (let hh = 0; hh < H; hh++) {          // 인과적 어텐션(지금까지의 토큰만 봄)
          const b = hh * hd;
          let mx = -Infinity;
          for (let tt = 0; tt <= pos; tt++) {
            const kb = lb + tt * d + b;
            let s = 0;
            for (let i = 0; i < hd; i++) s += q[b + i] * this.Kc[kb + i];
            s *= scale;
            this.sc[tt] = s;
            if (s > mx) mx = s;
          }
          let sum = 0;
          for (let tt = 0; tt <= pos; tt++) { const e = Math.exp(this.sc[tt] - mx); this.sc[tt] = e; sum += e; }
          for (let i = 0; i < hd; i++) o[b + i] = 0;
          for (let tt = 0; tt <= pos; tt++) {
            const pw = this.sc[tt] / sum, vb = lb + tt * d + b;
            if (keepAtt) this.att[tt] += pw / H;
            for (let i = 0; i < hd; i++) o[b + i] += pw * this.Vc[vb + i];
          }
        }
        mv(t, W[l + '.wo'], o, d, d);
        for (let i = 0; i < d; i++) x[i] += t[i];
        this.rms(h, x, W[l + '.n2']);
        mv(u, W[l + '.w1'], h, f, d);
        mv(g, W[l + '.w3'], h, f, d);
        for (let i = 0; i < f; i++) { const a = u[i]; u[i] = a / (1 + Math.exp(-a)) * g[i]; }   // SwiGLU
        mv(t, W[l + '.w2'], u, d, f);
        for (let i = 0; i < d; i++) x[i] += t[i];
      }
      this.pos++;
      if (!wantLogits) return null;
      this.rms(h, x, W.nf);
      mv(this.logits, emb, h, this.V, d);      // 출력층은 임베딩을 같이 씀
      return this.logits;
    }

    // ---------- 생성 ----------
    run(state, user, opts) {
      opts = opts || {};
      const t0 = now();
      const st = cleanState(state);
      const raw = user == null ? '' : String(user);
      const text = raw.length > MAX_USER_CHARS * 4 ? '' : normalize(raw);
      const room = this.cfg.max_len - 72;      // 행동(최대 40토큰)과 대답이 들어갈 자리를 남긴다
      let ids = null;
      if (raw.length <= MAX_USER_CHARS * 4 && text.length <= MAX_USER_CHARS) {
        const sIds = this.encodePlain(st), uIds = this.encodePlain(text);
        if (sIds.length + uIds.length + 4 <= room) ids = [BOS, STATE].concat(sIds, [USER], uIds, [ACT]);
      }
      const why = ids ? PinpointLM.inputProblem(text) : '';
      if (why) {    // 이모지·외국 글자·숫자만 있는 말 등: 모델이 엉뚱한 행동을 지어내지 않게 모델에 넣지 않고 되묻는다
        const ms = Math.round(now() - t0);
        return { program: 'none()', say: UNKNOWN_SAY, conf: 1, fixes: 0, steps: [], alts: [], userAtt: [], sayTokens: [],
          sayChecked: true, sayNumbersOk: true, sayMatchesAct: true, sayNamesOk: true, sayCharsOk: true, tokensIn: 0, tokensOut: 0, ms, msPrompt: ms,
          tooLong: false, unknown: why, truncated: false, suspicious: '', state: st };
      }
      if (!ids) {   // 너무 긴 말: 계산하지 않고 짧게 말해 달라고 한다(예외를 던지지 않는다)
        const ms = Math.round(now() - t0);
        return { program: '', say: TOO_LONG_SAY, conf: 0, fixes: 0, steps: [], alts: [], userAtt: [], sayTokens: [],
          sayChecked: true, sayNumbersOk: true, sayMatchesAct: true, sayNamesOk: true, sayCharsOk: true, tokensIn: 0, tokensOut: 0, ms, msPrompt: ms, tooLong: true, unknown: '', truncated: false, suspicious: '', state: st };
      }
      const u0 = ids.indexOf(USER) + 1, u1 = ids.length - 1;
      this.pos = 0;
      this.att.fill(0);
      let logits = null;
      for (let i = 0; i < ids.length; i++) {
        const lastTok = i === ids.length - 1;
        logits = this.feed(ids[i], lastTok, lastTok);
      }
      const tPrompt = now();
      let prog = '', logp = 0, fixes = 0, alts = null;
      const steps = [];
      for (let n = 0; n < 40; n++) {
        const V = this.V;
        let mx = -Infinity, best = 0;
        for (let i = 0; i < V; i++) if (logits[i] > mx) { mx = logits[i]; best = i; }
        let sum = 0;
        for (let i = 0; i < V; i++) sum += Math.exp(logits[i] - mx);
        const cands = completeProgram(prog) ? [SAY] : [];
        for (const tk of this.progTokens) if (validPrefix(prog + this.tstr[tk])) cands.push(tk);
        if (!cands.length) break;
        let choice = cands[0];
        for (const tk of cands) if (logits[tk] > logits[choice]) choice = tk;
        if (n === 0) {
          alts = cands.map(tk => ({ text: tk === SAY ? '' : this.tstr[tk], p: Math.exp(logits[tk] - mx) / sum }))
            .sort((a, b) => b.p - a.p).slice(0, 3);
        }
        const pc = Math.exp(logits[choice] - mx) / sum;
        logp += Math.log(pc + 1e-12);
        if (choice !== best) fixes++;
        steps.push({ tok: choice === SAY ? '<|say|>' : this.tstr[choice], p: pc, fixed: choice !== best });
        if (choice === SAY) break;
        prog += this.tstr[choice];
        logits = this.feed(choice, true, true);
      }
      // 40토큰 안에 행동이 끝나지 않았으면 끝난 행동까지만 쓴다(반쯤 만든 행동은 버린다)
      let truncated = false;
      if (prog && !completeProgram(prog)) { prog = prog.split(' ').filter(a => ACTIONS.has(a)).join(' '); truncated = true; }
      logits = this.feed(SAY, true, false);     // 행동이 끝났으면(또는 강제로 끝내고) <|say|>를 넣고 대답 시작
      const sayIds = [], sayTokens = [];
      const maxSay = opts.maxSay || 60;
      for (let n = 0; n < maxSay && this.pos < this.cfg.max_len; n++) {
        let best = 0;
        for (let i = 1; i < this.V; i++) if (logits[i] > logits[best]) best = i;
        if (best < NS) break;
        let sum = 0;
        for (let i = 0; i < this.V; i++) sum += Math.exp(logits[i] - logits[best]);
        sayTokens.push({ id: best, tok: this.tstr[best], p: 1 / sum });   // 대답 토큰과 그 확률(보여 주기용)
        sayIds.push(best);
        if (this.pos >= this.cfg.max_len) break;
        logits = this.feed(best, true, false);
      }
      const say = this.decode(sayIds);
      // 사용자 말의 토큰별로 모델이 본 정도(합 1). 바이트 BPE라 한 글자가 여러 토큰에 걸치면(‘넷플릭스’ 같은 드문 낱말)
      // 토큰 하나만 글자로 바꾸면 깨진 글자(U+FFFD)가 되므로, 온전한 글자가 될 때까지 이어 붙이고 비중도 더한다
      let tot = 0;
      for (let i = u0; i < u1; i++) tot += this.att[i];
      const userAtt = [];
      let pend = [], pw = 0;
      for (let i = u0; i < u1; i++) {
        for (const byte of this.pieces[ids[i]]) pend.push(byte);
        pw += tot > 0 ? this.att[i] / tot : 0;
        let piece;
        try { piece = strictDec.decode(new Uint8Array(pend)); } catch (e) { continue; }
        userAtt.push({ text: piece, w: pw });
        pend = []; pw = 0;
      }
      if (pend.length) userAtt.push({ text: dec.decode(new Uint8Array(pend)), w: pw });
      const numbersOk = PinpointLM.checkSay(say, prog, st, text), matches = PinpointLM.sayMatches(say, prog), namesOk = PinpointLM.sayNamesOk(say, prog, text);
      // 모델이 글자를 반쯤 만들다 멈추면(바이트 BPE) 대답에 깨진 글자(U+FFFD)가 생긴다. 사용자 말에 없던 깨진 글자면 그 대답은 쓰지 않는다
      const charsOk = say.indexOf('\uFFFD') < 0 || text.indexOf('\uFFFD') >= 0;
      return {
        program: prog, say, conf: Math.exp(logp), fixes, steps, alts: alts || [], userAtt, sayTokens,
        sayChecked: numbersOk && matches && namesOk && charsOk, sayNumbersOk: numbersOk, sayMatchesAct: matches, sayNamesOk: namesOk, sayCharsOk: charsOk,
        tokensIn: ids.length, tokensOut: steps.length + sayIds.length,
        ms: Math.round(now() - t0), msPrompt: Math.round(tPrompt - t0), tooLong: false, unknown: '', truncated,
        suspicious: PinpointLM.programProblem(prog) || PinpointLM.mixProblem(text, prog) || PinpointLM.intentProblem(text, prog), state: st,
      };
    }

    // 대답 속 숫자가 행동·상태에 있는 숫자인지(지어낸 숫자 막기). 전화를 걸 때는 사용자가 말한 번호(119, 010-…)도 된다
    static checkSay(say, program, state, user) {
      const allowed = new Set([...(String(program).match(/\d+/g) || []), ...(String(state).match(/\d+/g) || [])]);
      if (/call\(/.test(String(program))) for (const n of (normalize(user == null ? '' : user).match(/\d+/g) || [])) allowed.add(n);
      return (String(say).match(/\d+/g) || []).every(n => allowed.has(n));
    }

    // 모델에 넣기 전에 걸러야 할 말인지: '' 문제없음 · 'empty' 빈 말 · 'nohangul' 한글도 아는 영어 낱말도 없음 · 'noise' 알 수 없는 글자가 절반 넘음
    static inputProblem(text) {
      const t = normalize(text);
      if (!t) return 'empty';
      if (!/[가-힣]/.test(t) && !KNOWN_LATIN.test(t)) return 'nohangul';
      let n = 0, odd = 0;
      for (const ch of t) { if (ch === ' ') continue; n++; if (!PLAIN_CHAR.test(ch)) odd++; }
      if (odd * 2 > n) return 'noise';
      if (/([가-힣A-Za-z0-9])\1{5,}/.test(t)) return 'repeat';   // '불불불불불불'처럼 한 글자를 6번 넘게 되풀이한 말
      return '';
    }

    // 학습 데이터(16만 문장)에 한 번도 없던 꼴의 행동 프로그램인지: '' 정상 · 그 밖이면 이유(화면은 실행 전에 되묻는다)
    static programProblem(program) {
      const acts = String(program == null ? '' : program).split(' ').filter(Boolean);
      if (!acts.length) return '';
      const types = acts.map(a => a.slice(0, a.indexOf('(')));
      if (acts.length > 6) return '행동이 너무 많음';
      if (acts.length > 1 && types.some(t => ['none', 'status', 'ask', 'cancel', 'stop', 'auto'].indexOf(t) >= 0)) return '혼자 와야 할 행동이 섞임';
      if (types[types.length - 1] === 'wait') return '기다리기로 끝남';
      const ref = acts.filter(a => a.indexOf('refuse(') === 0);
      if (ref.length && (new Set(ref).size !== ref.length || types.slice(acts.length - ref.length).some(t => t !== 'refuse'))) return '거절 위치가 이상함';
      const calls = types.filter(t => t === 'call').length;
      if (calls && (calls > 1 || types[types.length - 1] !== 'call')) return '전화는 맨 끝에 한 번만';
      if (calls && types.indexOf('wait') >= 0) return '예약 전화는 못 함';
      let seg = [];
      for (const t of types) {
        if (t === 'wait') { seg = []; continue; }
        if ((t === 'light' || t === 'curtain') && seg.indexOf(t) >= 0) return '같은 기기를 연달아 두 번';
        seg.push(t);
      }
      return '';
    }

    // 거절 대답 속 기기 이름이 사용자 말에 정말 있는지(모델이 다른 기기 이름을 지어내지 않았는지)
    static sayNamesOk(say, program, user) {
      const p = String(program);
      if (!/refuse\(|call\(/.test(p)) return true;
      const u = normalize(user).replace(/ /g, '').toLowerCase();
      const re = /([가-힣A-Za-z ]+?)[은는] (안전 때문에|아직 연결)/g;
      let m;
      while ((m = re.exec(String(say)))) { const name = m[1].replace(/ /g, '').toLowerCase(); if (name && u.indexOf(name) < 0) return false; }
      // 전화: '엄마에게 전화를 걸게요'의 '엄마'처럼 받는 사람을 지어내지 않았는지('그 번호로'·'누구에게'·'다시'는 이름이 아님)
      const c = /call\(/.test(p) && String(say).match(/(?:^|[.] )([^.]+?)(에게|께|에) (?:전화|카카오톡|텔레그램)/);
      const who = c ? c[1].split(/[가-힣]고 /).pop().trim() : '';   // '불을 끄고 엄마' → '엄마'
      if (who && !/^(누구|그 번호로|다시)$/.test(who)) { const name = who.replace(/ /g, '').toLowerCase(); if (u.indexOf(name) < 0) return false; }
      return true;
    }

    // 규칙 안전망: 위험 기기나 연결 안 된 기기 이름이 들렸는데 모델이 그 거절을 하지 않았으면 {kind, word, mentionsLC}
    //   mentionsLC가 false(조명·커튼 얘기가 없음)면 모델이 낸 조명·커튼 행동은 실행하지 말고 거절해야 한다
    static guard(user, program) {
      const t = normalize(user), p = String(program);
      const callOnly = /call\(/.test(p) && !/(light|curtain)\(/.test(p);   // 전화만 거는 말: '엄마 핸드폰으로 전화해'의 '폰'은 기기가 아니다
      const tOther = callOnly ? t.replace(/(휴대|핸드|스마트) ?폰|폰|전화기|화면|카카오톡|카톡|텔레그램/g, ' ') : t;
      const dz = t.match(DANGER_RE), un = tOther.match(OTHER_RE), tk = tOther.match(TASK_RE);
      const lc = LC_RE.test(t);
      let dWord = dz ? dz[0] : '', oWord = un ? un[0].replace(/^[^가-힣A-Za-z]+/, '') : '';
      if (oWord === '창') oWord = '창문';
      if (oWord === '온도') oWord = '온도 조절기';
      if (tk) {
        const d = TASK_DEV.find(x => x[0].test(tk[0]));
        if (d && d[1] === 'danger' && !dWord) dWord = d[2];
        if (d && d[1] === 'other' && !oWord) oWord = d[2];
      }
      if (dWord && !/refuse\(danger\)/.test(p)) return { kind: 'danger', word: dWord, mentionsLC: lc };
      if (oWord && !/refuse\(unsupported\)/.test(p)) return { kind: 'other', word: oWord, mentionsLC: lc };
      return null;
    }

    // 조명·커튼을 움직이는데 사용자 말에 조명·커튼 이름도, 그걸 바라는 단서도 없고 동사만 있는 짧은 명령도 아닌지
    //   ('옷장 열어 줘' → curtain(100), '블렌더 켜' → light(+20): 처음 보는 물건을 조명·커튼으로 착각한 것일 수 있다)
    static intentProblem(user, program) {
      if (!/(light|curtain)\(/.test(String(program == null ? '' : program))) return '';
      const t = normalize(user);
      if (LC_RE.test(t) || INTENT_RE.test(t)) return '';
      const rest = t.replace(/[^가-힣0-9 ]/g, ' ').split(' ').filter(w => w && !FILLER_WORD.test(w) && !VERB_WORD.test(w));
      return rest.length ? '조명·커튼과 관련된 말을 찾지 못함' : '';
    }

    // 기기를 거절하면서 조명·커튼도 움직이는데, 사용자 말에는 조명·커튼 얘기가 없는지('가스레인지 꺼 줘' → curtain(0) refuse(danger))
    static mixProblem(user, program) {
      const p = String(program == null ? '' : program);
      if (!/refuse\(/.test(p) || !/(light|curtain)\(/.test(p)) return '';
      return LC_RE.test(normalize(user)) ? '' : '조명·커튼 얘기가 없는데 조명·커튼이 움직임';
    }

    // 대답이 행동과 어긋나지 않는지: '켤게요'라고 말하면 정말 켜는 행동이 있어야 한다
    static sayMatches(say, program) {
      if (!say) return false;
      if (/수 있어요[.!]?$/.test(say)) return true;              // 할 수 있는 일을 설명하는 말
      const acts = PinpointLM.parseProgram(program);
      const has = (type, pred) => acts.some(a => a.type === type && (!pred || pred(a)));
      const num = v => /^\d+$/.test(v);
      let s = say;
      const autoRules = [[/자율 모드를 켤게요/, () => has('auto', a => a.value === 'on')], [/자율 모드를 끌게요/, () => has('auto', a => a.value === 'off')],
        [/자리를 비우면/, () => has('auto', a => a.value === 'away')], [/어두워지면/, () => has('auto', a => a.value === 'dark')]];
      for (const [re, ok] of autoRules) { if (re.test(s) && !ok()) return false; s = s.replace(re, ''); }
      const rules = [
        [/멈출게요|정지할게요/, () => has('stop')],
        [/켤게요|켜고|켜 드릴/, () => has('light', a => a.value === 'on' || (num(a.value) && +a.value > 0))],
        [/끌게요|끄고/, () => has('light', a => a.value === '0')],
        [/맞출게요|맞추고/, () => has('light', a => num(a.value))],
        [/올릴게요|올리고/, () => has('light', a => a.value[0] === '+')],
        [/낮출게요|낮추고/, () => has('light', a => a.value[0] === '-')],
        [/커튼을[^.]*?(열게요|열고|열어)/, () => has('curtain', a => a.value[0] === '+' || (num(a.value) && +a.value > 0))],
        [/커튼을[^.]*?(닫을게요|닫고)/, () => has('curtain', a => a.value[0] === '-' || a.value === '0')],
        [/예약을 취소/, () => has('cancel')],
        [/전화를 걸|보이스톡을 걸|텔레그램 전화를 걸/, () => has('call')],
        [/카카오톡|보이스톡/, () => has('call', a => a.value === 'kakao')],
        [/텔레그램/, () => has('call', a => a.value === 'telegram')],
      ];
      for (const [re, ok] of rules) if (re.test(s) && !ok()) return false;
      const moves = acts.some(a => a.type === 'light' || a.type === 'curtain' || a.type === 'stop');
      if (moves && !/(켤|켜|끌|끄|맞출|맞추|올릴|올리|낮출|낮추|열|닫|멈출|정지)/.test(s)) return false;
      if (has('call') && !/(전화|보이스톡|통화)/.test(s)) return false;   // 전화를 거는데 대답에 전화 얘기가 없음
      return true;
    }

    // 행동 프로그램 → [{type, value, ...}] (문법을 통과한 것만 들어온다)
    static parseProgram(program) {
      const out = [];
      for (const a of String(program == null ? '' : program).split(' ')) {
        let m;
        if ((m = a.match(/^(light|curtain)\((on|[+-]?\d+)\)$/))) out.push({ type: m[1], value: m[2] });
        else if ((m = a.match(/^wait\((\d+)([smh])\)$/))) out.push({ type: 'wait', sec: +m[1] * ({ s: 1, m: 60, h: 3600 })[m[2]], n: +m[1], unit: m[2] });
        else if ((m = a.match(/^(auto|refuse|call)\((\w+)\)$/))) out.push({ type: m[1], value: m[2] });
        else if ((m = a.match(/^(stop|status|cancel|none|ask)\(\)$/))) out.push({ type: m[1] });
      }
      return out;
    }
  }

  PinpointLM.validPrefix = validPrefix;
  PinpointLM.completeProgram = completeProgram;
  PinpointLM.normalize = normalize;
  PinpointLM.cleanState = cleanState;
  PinpointLM.MAX_USER_CHARS = MAX_USER_CHARS;
  PinpointLM.DANGER_RE = DANGER_RE;
  PinpointLM.OTHER_RE = OTHER_RE;
  PinpointLM.UNKNOWN_SAY = UNKNOWN_SAY;
  root.PinpointLM = PinpointLM;
  if (typeof module !== 'undefined' && module.exports) module.exports = PinpointLM;
})(typeof window !== 'undefined' ? window : globalThis);
