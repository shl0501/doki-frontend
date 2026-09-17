/* No app imports, cookies, auth, APIs, or live score calculation. All events below are samples. */
(() => {
  'use strict';
  const designs = {
    a: { file:'a-arcade.html', name:'아케이드', english:'ARCADE', caption:'정통 HP 게이지', title:'한 턴의 손맛.', description:'영상 상단을 가로지르는 <strong>각진 HP 바</strong>. 밝은 잔상이 먼저 도착하고, 호감도와 숫자가 뒤따라 채워져요.', tags:['상단 · 가로형', '선행 잔상', '760ms'], duration:760, recommend:'<b>게임 느낌을 원하면 A.</b> 전투의 타격감은 가져오되, 얼굴이나 화면 전체는 흔들지 않아요.' },
    b: { file:'b-signal.html', name:'시그널', english:'SIGNAL', caption:'얇고 조용한 반응', title:'대화에 더 가까이.', description:'얇은 선과 작은 숫자만 영상 위에 남겨요. <strong>짧은 빛 한 번</strong>으로 변화를 알리고 바로 대화에 집중하게 해요.', tags:['상단 · 최소 면적', '짧은 빛', '440ms'], duration:440, recommend:'<b>현재 웹의 절제된 분위기에는 B.</b> 호감도는 계속 보이지만 영상보다 먼저 눈에 들어오지 않아요.' },
    c: { file:'c-cockpit.html', name:'콕핏', english:'COCKPIT', caption:'한 칸씩 차는 보상', title:'차오름이 확실하게.', description:'하단에 놓인 <strong>20칸 계기판</strong>. 칸들이 순서대로 점등되고 큰 숫자가 올라가서 한 턴의 변화를 또렷하게 보여줘요.', tags:['하단 · 분할형', '순차 점등', '880ms'], duration:880, recommend:'<b>보상 체감을 키우려면 C.</b> 자막은 계기판 위로 올려 겹치지 않게 해요. 칸은 눈금이지 별도 보상이 아니에요.' },
    d: { file:'d-vertical.html', name:'버티컬', english:'VERTICAL', caption:'옆으로 비켜선 HUD', title:'얼굴은 온전히.', description:'오른쪽 가장자리에 선 <strong>세로형 게이지</strong>. 점수가 아래에서 위로 차오르고, 변화량이 옆으로 가볍게 떠올라요.', tags:['우측 · 세로형', '수직 충전', '680ms'], duration:680, recommend:'<b>세로 영상의 옆 여백을 쓰려면 D.</b> 영상 중앙과 하단을 비워 표정과 자막을 가장 넓게 살려요.' },
    e: { file:'e-orbit.html', name:'오빗', english:'ORBIT', caption:'숫자를 감싸는 링', title:'작지만 분명하게.', description:'호감도 숫자를 둘러싼 <strong>작은 원형 게이지</strong>. 호를 따라 차오른 뒤 작은 파동이 한 번 퍼져요. HP 바보다 부드러운 대안이에요.', tags:['좌상단 · 원형', '호 충전 + 파동', '720ms'], duration:720, recommend:'<b>게임성을 낮추고 감성을 남기려면 E.</b> 점수는 또렷하게, 효과는 한 번만. 하트가 화면을 뒤덮지는 않아요.' },
  };
  const paths = {
    heart:'<path d="M20.8 4.6a5.5 5.5 0 0 0-7.8 0L12 5.7l-1.1-1.1a5.5 5.5 0 0 0-7.8 7.8L12 21l8.8-8.6a5.5 5.5 0 0 0 0-7.8Z"/>',
    camera:'<rect x="3" y="5" width="13" height="14" rx="2"/><path d="m16 10 5-3v10l-5-3"/>',
    play:'<path d="m8 4 13 8-13 8Z"/>', pause:'<path d="M8 5v14M16 5v14"/>',
    reset:'<path d="M3 10a9 9 0 1 1 2 8M3 4v6h6"/>', arrow:'<path d="M5 12h14m-6-6 6 6-6 6"/>',
    sun:'<circle cx="12" cy="12" r="4"/><path d="M12 2v2m0 16v2M2 12h2m16 0h2M5 5l1.5 1.5m11 11L19 19M5 19l1.5-1.5m11-11L19 5"/>',
  };
  const icon = name => `<svg viewBox="0 0 24 24" aria-hidden="true">${paths[name] || paths.heart}</svg>`;
  const key = Object.hasOwn(designs, document.body.dataset.concept) ? document.body.dataset.concept : 'a';
  const design = designs[key];
  const osReduced = matchMedia('(prefers-reduced-motion: reduce)');
  let theme = 'dark';
  try { theme = sessionStorage.getItem('affinity-study-theme') || 'dark'; } catch { /* file/privacy modes */ }
  document.body.dataset.theme = theme;
  const value = (extra = '') => `<span class="hud-value mono ${extra}"><b data-score>42</b><small>/ 100</small></span>`;
  const title = () => `<span class="hud-title">${icon('heart')} 호감도 <small>AFFINITY</small></span>`;
  const track = () => '<div class="gauge-track"><div class="gauge-ghost"></div><div class="gauge-fill"></div><div class="gauge-glint"></div></div>';
  const notice = () => '<span class="hud-notice" data-state="idle">현재 호감도</span><span class="delta" aria-hidden="true"></span>';
  const hud = {
    a: `<div class="hud-heading">${title()}${value()}</div><div class="gauge-shell">${track()}</div><div class="gauge-scale mono"><span>0</span><span>25</span><span>50</span><span>75</span><span>100</span></div>${notice()}`,
    b: `<div class="hud-heading">${title()}${value()}</div>${track()}${notice()}`,
    c: `<div class="cockpit-head"><div class="cockpit-icon">${icon('heart')}</div><span class="hud-title">호감도<small>AFFINITY METER</small></span>${value()}</div>${track()}${notice()}`,
    d: `${title()}${value()}<div class="vertical-system">${track()}<div class="vertical-ticks">${'<i></i>'.repeat(11)}</div><div class="gauge-scale mono"><span>100</span><span>50</span><span>0</span></div></div><span class="vertical-label">AFFINITY</span>${notice()}`,
    e: `<div class="orbit"><svg class="orbit-svg" viewBox="0 0 118 118" aria-hidden="true"><circle class="orbit-bg" cx="59" cy="59" r="50"/><circle class="orbit-ghost" cx="59" cy="59" r="50"/><circle class="orbit-fill" cx="59" cy="59" r="50"/></svg><div class="orbit-number">${icon('heart')}<b class="mono" data-score>42</b><small class="mono">/ 100</small></div></div><span class="hud-title">호감도</span>${notice()}`,
  };
  document.querySelector('#app').innerHTML = `
    <header class="masthead"><div class="masthead-left"><a class="brand" href="index.html" aria-label="호감도 시안 처음으로">doki<span>labs</span></a><span class="edition">INTERACTION STUDIES / 01</span></div><div class="masthead-right"><span class="sample-badge">PROTOTYPE · 샘플 데이터</span><button class="theme-btn" id="theme" aria-label="라이트 모드로 전환">${icon('sun')}</button></div></header>
    <main class="page"><section class="intro"><div><p class="eyebrow">VIDEO CALL / AFFINITY HUD EXPLORATION</p><h1>호감도, <span>눈에 보이게.</span></h1></div><p class="intro-copy"><strong>한 번의 대화, 한 번의 반응.</strong><br>같은 영상과 점수로 5가지 움직임을 비교해 보세요.</p></section>
    <nav class="concept-nav" aria-label="호감도 UI 시안 선택">${Object.entries(designs).map(([id,item]) => `<a class="concept-link" href="${item.file}" ${id===key?'aria-current="page"':''}><span class="letter mono">${id.toUpperCase()}</span><span><strong>${item.name}</strong><small>${item.caption}</small></span><span class="arrow">${icon('arrow')}</span></a>`).join('')}</nav>
    <div class="preview-layout"><section class="preview-column" aria-label="영상 위 호감도 미리보기"><header class="call-top"><div class="call-identity">${icon('camera')}<b>이하은</b><span>영상통화 UI 미리보기</span></div><div class="call-meta"><span>반복 영상 · 음소거</span><button class="video-btn" id="video-toggle" aria-label="샘플 영상 재생" aria-pressed="false">${icon('play')}<span>재생</span></button></div></header>
    <div class="call-stage" id="stage"><div class="backdrop"></div><video id="portrait" class="portrait-video" src="portrait.mp4" poster="portrait.jpg" muted loop playsinline preload="metadata" aria-label="이하은의 음소거 샘플 영상"></video><div class="media-fallback" hidden>영상 대신 사진으로 미리보는 중</div><div class="hud hud-${key}" role="meter" aria-label="호감도 샘플 점수" aria-valuemin="0" aria-valuemax="100" aria-valuenow="42">${hud[key]}</div><div class="subtitle"><span class="speaker" id="speaker">샘플 대화</span><p><span id="dialogue">대화가 끝나는 순간, 마음의 변화를 확인해 보세요.</span></p></div><div class="stage-tag"><i></i> SIMULATED CALL</div><span class="frame-marker mono">${key.toUpperCase()} / ${design.english}</span></div>
    <div class="sandbox"><div class="sandbox-heading"><b>다음 대화의 샘플 변화량</b><span>실제 호감도 계산 아님</span></div><div class="presets" role="group" aria-label="샘플 점수 변화량"><button class="preset" data-delta="8" aria-pressed="true"><span>작은 상승</span><b class="mono">+8</b></button><button class="preset" data-delta="18" aria-pressed="false"><span>큰 상승</span><b class="mono">+18</b></button><button class="preset" data-delta="0" aria-pressed="false"><span>그대로</span><b class="mono">±0</b></button><button class="preset" data-delta="-6" aria-pressed="false"><span>작은 하락</span><b class="mono">−6</b></button></div><div class="playback-controls"><button class="play-button" id="play">${icon('play')}<span>대화 한 턴 재생</span></button><button class="reset-button" id="reset" aria-label="42점으로 초기화" title="42점으로 초기화">${icon('reset')}</button><button class="retry-button" id="retry" hidden>평가 재수신</button><label class="repeat-control"><input type="checkbox" id="repeat">자동 반복</label></div><p class="sandbox-note">점수는 버튼을 누를 때가 아니라, 답변 재생과 샘플 평가가 모두 끝난 뒤 반영돼요.</p></div></section>
    <aside class="inspector" aria-label="선택한 시안 설명과 재생 설정"><div class="inspector-info"><div class="inspector-top"><span class="eyebrow">CONCEPT ${key.toUpperCase()} / ${design.english}</span><span class="concept-number mono">0${Object.keys(designs).indexOf(key)+1} — 05</span></div><h2>${design.title}</h2><p class="design-description">${design.description}</p><div class="motion-notes">${design.tags.map(t=>`<span>${t}</span>`).join('')}</div></div>
    <section class="sequence"><div class="section-label"><b>반영 타이밍</b><span class="mono" id="elapsed">0.0s</span></div><ol class="timeline"><li data-step="1"><span class="step-dot mono">1</span><div><b>내 말</b><small>전송 직후엔 점수 유지</small></div></li><li data-step="2"><span class="step-dot mono">2</span><div><b>캐릭터 답변</b><small>표정과 대사에 먼저 집중</small></div></li><li data-step="3"><span class="step-dot mono">3</span><div><b>호감도 반영</b><small id="motion-caption">확정값 수신 + 답변 재생 종료</small></div></li></ol><div class="telemetry"><span>샘플 평가 수신</span><b id="delivery">대기 전</b></div><div class="telemetry"><span>이번 변화</span><b class="mono" id="change">—</b></div></section>
    <section class="settings"><div class="section-label"><b>예외 상황도 확인해 보세요</b></div><label class="setting-row" for="latency"><span>평가 응답</span><select id="latency"><option value="normal">일반 · 답변 중 도착</option><option value="late">지연 · 답변 뒤 도착</option><option value="error">실패 · 점수 유지</option></select></label><label class="setting-row" for="start-score"><span>현재 샘플 점수</span><output for="start-score" id="score-output" class="mono">42 / 100</output></label><input class="score-range" id="start-score" type="range" min="0" max="100" value="42" aria-label="현재 샘플 호감도"><div class="setting-checks"><label><input type="checkbox" id="reduced" ${osReduced.matches?'checked':''}>모션 최소화</label><label><input type="checkbox" id="sound">상승 효과음</label></div></section><p class="recommendation">${design.recommend}</p></aside></div>
    <details class="principles"><summary>실제 서비스에 연결할 때의 공통 원칙</summary><div class="principles-content"><div><h3>보이는 수치도 서버가 결정</h3><p>0–100과 변화량은 연출용 샘플이에요. 현재 백엔드의 여러 호감도 축을 하나의 점수로 보여줄 기준과 웹 전달 계약은 별도로 정해야 해요.</p></div><div><h3>늦게 와도 임의로 올리지 않기</h3><p>이전 점수를 유지한 채 반영을 기다려요. 턴별 확정값은 한 번만 적용하고, 재접속 시에는 획득 효과 없이 마지막 확정값을 복원해요.</p></div><div><h3>호감도 ≠ 성공 확률</h3><p>100점 연출이 고백이나 스테이지 성공을 의미하지 않아요. 감소는 조용하게, 변화가 없으면 그대로. 화면 전체 흔들림과 연속 보너스는 넣지 않았어요.</p></div></div></details>
    <footer class="page-footer"><span>DESIGN EXPLORATION · 2026.09 · DOKILABS</span><span>샘플 점수·샘플 대사 / 기존 캐릭터 미디어 / API 호출·통화 과금 없음</span></footer><div id="announcement" class="sr-only" role="status" aria-live="polite" aria-atomic="true"></div></main>`;

  const $ = sel => document.querySelector(sel);
  const stage = $('#stage'), video = $('#portrait'), scoreNode = $('[data-score]');
  const state = { score:42, delta:8, busy:false, generation:0, turn:0, pending:null, timers:new Set(), raf:0, autoTimer:0, received:new Set(), audio:null };
  const reduced = () => $('#reduced').checked || osReduced.matches;
  const announce = text => { $('#announcement').textContent = text; };
  function schedule(fn, delay) {
    const generation = state.generation;
    const handle = setTimeout(() => { state.timers.delete(handle); if (generation === state.generation) fn(); }, delay);
    state.timers.add(handle);
    return handle;
  }
  function stopTimers() {
    state.generation++;
    state.timers.forEach(clearTimeout);
    state.timers.clear();
    cancelAnimationFrame(state.raf);
    state.autoTimer = 0;
  }
  function setScore(score, ghost = score) {
    state.score = Math.max(0, Math.min(100, score));
    stage.style.setProperty('--score', state.score);
    stage.style.setProperty('--ghost', ghost);
    scoreNode.textContent = String(Math.round(state.score)).padStart(2,'0');
    $('#score-output').value = `${Math.round(state.score)} / 100`;
    $('#start-score').value = String(state.score);
  }
  function setNotice(text, status = 'idle') {
    $('.hud-notice').textContent = text;
    $('.hud-notice').dataset.state = status;
  }
  function setStep(step) {
    document.querySelectorAll('[data-step]').forEach(el => {
      const n = Number(el.dataset.step);
      el.classList.toggle('active', n === step);
      el.classList.toggle('done', n < step);
    });
  }
  function setBusy(busy) {
    state.busy = busy;
    $('#play').disabled = busy;
    $('#play span').textContent = busy ? '대화 재생 중…' : '대화 한 턴 재생';
    document.querySelectorAll('.preset, #latency, #start-score').forEach(el => { el.disabled = busy; });
  }
  function reset(score = 42, keepRepeat = false) {
    stopTimers();
    state.pending = null;
    if (!keepRepeat) $('#repeat').checked = false;
    setScore(score);
    $('.hud').setAttribute('aria-valuenow', String(Math.round(score)));
    stage.classList.remove('is-scoring','is-negative','is-neutral');
    $('#retry').hidden = true;
    $('#elapsed').textContent = '0.0s';
    $('#delivery').textContent = '대기 전';
    $('#delivery').classList.remove('received');
    $('#change').textContent = '—';
    $('#motion-caption').textContent = '확정값 수신 + 답변 재생 종료';
    $('#speaker').textContent = '샘플 대화';
    $('#dialogue').textContent = '대화가 끝나는 순간, 마음의 변화를 확인해 보세요.';
    setNotice('현재 호감도');
    setStep(0);
    setBusy(false);
  }
  function audioUnlock() {
    if (!$('#sound').checked) return;
    try { state.audio ??= new (window.AudioContext || window.webkitAudioContext)(); void state.audio.resume().catch(()=>{}); } catch { /* no sound support */ }
  }
  function chime(delta) {
    if (!$('#sound').checked || delta <= 0 || !state.audio || state.audio.state !== 'running') return;
    const ctx = state.audio, start = ctx.currentTime;
    [587.33,880].forEach((frequency,i) => {
      const osc = ctx.createOscillator(), gain = ctx.createGain();
      osc.type = 'sine'; osc.frequency.value = frequency;
      gain.gain.setValueAtTime(0, start+i*.075);
      gain.gain.linearRampToValueAtTime(.032, start+i*.075+.016);
      gain.gain.exponentialRampToValueAtTime(.0001, start+i*.075+.25);
      osc.connect(gain); gain.connect(ctx.destination);
      osc.start(start+i*.075); osc.stop(start+i*.075+.28);
      osc.onended=()=>{osc.disconnect();gain.disconnect();};
    });
  }
  const samples = {
    8: ['오늘 힘들었다고 했잖아. 지금은 좀 괜찮아?', '응, 기억해 줬네. 물어봐 줘서 고마워.'],
    18: ['네가 좋아한다던 그곳, 나중에 같이 가고 싶어.', '정말? 나도 너랑 같이 가면 좋겠다고 생각했어.'],
    0: ['오늘은 집에서 쉬었어.', '그랬구나. 가끔은 그런 하루도 필요하지.'],
    '-6': ['네 얘기보다 내 얘기 먼저 들어 봐.', '잠깐만, 나도 하고 있던 이야기를 마저 하고 싶어.'],
  };
  function run() {
    if (state.busy) return;
    audioUnlock();
    const score = Math.round(state.score);
    reset(score, true);
    const turn = { id:++state.turn, from:score, to:Math.max(0,Math.min(100,score+state.delta)), confirmed:false, replyEnded:false, applied:false, failed:false, started:performance.now() };
    state.pending = turn;
    setBusy(true);
    setStep(1);
    const sample = samples[state.delta];
    $('#speaker').textContent = '나 · 샘플 대사';
    $('#dialogue').textContent = sample[0];
    $('#delivery').textContent = '평가 중';
    setNotice('대화 중 · 점수 유지');
    announce('샘플 대화 시작. 답변 재생이 끝날 때까지 호감도를 유지합니다.');
    const mode = $('#latency').value;
    const tick = () => {
      if (!state.busy || state.pending !== turn) return;
      $('#elapsed').textContent = `${((performance.now()-turn.started)/1000).toFixed(1)}s`;
      schedule(tick, 100);
    };
    tick();
    schedule(() => {
      setStep(2);
      $('#speaker').textContent = '이하은 · 샘플 대사';
      $('#dialogue').textContent = sample[1];
      setNotice('답변 재생 중 · 점수 유지');
    }, 650);
    schedule(() => {
      turn.replyEnded = true;
      if (!turn.confirmed) {
        setNotice('반영 대기', 'pending');
        $('#motion-caption').textContent = '답변 종료 · 평가 수신을 기다려요';
      }
      tryApply(turn);
    }, 2400);
    schedule(() => {
      if (mode === 'error') {
        turn.failed = true;
        $('#delivery').textContent = '수신 실패 · 유지';
        setNotice('연결 지연 · 점수 유지', 'error');
        $('#motion-caption').textContent = '실패를 0점이나 감점으로 바꾸지 않아요';
        $('#retry').hidden = false;
        setBusy(false);
        announce(`샘플 평가 수신 실패. 이전 호감도 ${turn.from}점을 유지합니다.`);
      } else receive(turn);
    }, mode === 'normal' ? 1350 : 4300);
  }
  function receive(turn) {
    if (state.pending !== turn || state.received.has(turn.id)) return;
    state.received.add(turn.id);
    // Bound sample history; no persistence, and no replay effect after reset.
    if (state.received.size > 100) state.received.delete(state.received.values().next().value);
    turn.confirmed = true;
    $('#delivery').textContent = `확정값 ${turn.to} 수신`;
    $('#delivery').classList.add('received');
    if (!turn.replyEnded) setNotice('평가 완료 · 답변 뒤 반영');
    tryApply(turn);
  }
  function tryApply(turn) {
    if (state.pending !== turn || turn.applied || !turn.confirmed || !turn.replyEnded) return;
    turn.applied = true;
    setStep(3);
    const delta = turn.to-turn.from;
    const label = delta > 0 ? `+${delta}` : delta < 0 ? `−${Math.abs(delta)}` : '변화 없음';
    $('.delta').textContent = label;
    $('#change').textContent = `${turn.from} → ${turn.to} (${delta === 0 ? '±0' : label})`;
    $('#motion-caption').textContent = delta === 0 ? '변화 없음 · 충전 효과 생략' : `${design.duration}ms · ${delta > 0 ? '상승' : '차분한 감소'} 모션`;
    stage.classList.add('is-scoring');
    stage.classList.toggle('is-negative', delta < 0);
    stage.classList.toggle('is-neutral', delta === 0);
    setNotice(delta === 0 ? '변화 없음' : `이번 대화 ${label}`, 'settled');
    chime(delta);
    const start = performance.now(), generation = state.generation;
    const duration = reduced() || delta === 0 ? 0 : design.duration;
    stage.style.setProperty('--ghost', delta >= 0 ? turn.to : turn.from);
    function frame(now) {
      if (state.generation !== generation) return;
      const t = duration === 0 || reduced() ? 1 : Math.min(1,(now-start)/duration);
      let progress;
      if (key === 'c' && delta > 0) progress = Math.floor(t*10)/10;
      else if (key === 'a' && delta > 0) progress = Math.pow(Math.max(0,(t-.12)/.88),.7);
      else progress = 1-Math.pow(1-t,3);
      const displayed = t >= 1 ? turn.to : turn.from+delta*progress;
      setScore(displayed, delta >= 0 || t >= 1 ? turn.to : turn.from);
      if (t < 1) state.raf = requestAnimationFrame(frame);
      else {
        setScore(turn.to);
        $('.hud').setAttribute('aria-valuenow', String(turn.to));
        setStep(4);
        setBusy(false);
        $('#elapsed').textContent = `${((performance.now()-turn.started)/1000).toFixed(1)}s`;
        announce(`호감도 ${turn.from}에서 ${turn.to}. ${label}. 샘플 점수입니다.`);
        schedule(() => stage.classList.remove('is-scoring'), 1000);
        if ($('#repeat').checked) state.autoTimer = schedule(() => {
          if ($('#repeat').checked && !state.busy) run();
        }, 2100);
      }
    }
    state.raf = requestAnimationFrame(frame);
  }
  $('#play').addEventListener('click', run);
  $('#reset').addEventListener('click', () => { reset(); announce('샘플 점수를 42점으로 초기화했습니다.'); });
  $('#retry').addEventListener('click', () => {
    const turn = state.pending;
    if (!turn || !turn.failed || turn.applied || state.busy) return;
    $('#retry').hidden = true;
    setBusy(true);
    $('#delivery').textContent = '다시 수신 중';
    setNotice('반영 대기', 'pending');
    schedule(() => receive(turn), 650);
  });
  document.querySelectorAll('.preset').forEach(button => button.addEventListener('click', () => {
    state.delta = Number(button.dataset.delta);
    document.querySelectorAll('.preset').forEach(el => el.setAttribute('aria-pressed', String(el===button)));
  }));
  $('#start-score').addEventListener('input', event => {
    const score = Number(event.target.value);
    reset(score);
  });
  $('#repeat').addEventListener('change', () => {
    if ($('#repeat').checked && !state.busy) run();
    else if (!$('#repeat').checked && state.autoTimer) {
      clearTimeout(state.autoTimer); state.timers.delete(state.autoTimer); state.autoTimer = 0;
    }
  });
  function updateMotion() {
    document.body.dataset.reduced = String(reduced());
    if (reduced()) video.pause();
  }
  $('#reduced').addEventListener('change', updateMotion);
  osReduced.addEventListener('change', updateMotion);
  $('#sound').addEventListener('change', audioUnlock);
  function syncTheme() { $('#theme').setAttribute('aria-label', document.body.dataset.theme === 'dark' ? '라이트 모드로 전환' : '다크 모드로 전환'); }
  $('#theme').addEventListener('click', () => {
    document.body.dataset.theme = document.body.dataset.theme === 'dark' ? 'light' : 'dark';
    try { sessionStorage.setItem('affinity-study-theme', document.body.dataset.theme); } catch { /* optional */ }
    syncTheme();
  });
  function syncVideo() {
    $('#video-toggle').innerHTML = `${icon(video.paused ? 'play' : 'pause')}<span>${video.paused ? '재생' : '정지'}</span>`;
    $('#video-toggle').setAttribute('aria-label', video.paused ? '샘플 영상 재생' : '샘플 영상 일시 정지');
    $('#video-toggle').setAttribute('aria-pressed', String(!video.paused));
  }
  video.addEventListener('play', syncVideo);
  video.addEventListener('pause', syncVideo);
  video.addEventListener('error', () => { $('.media-fallback').hidden = false; syncVideo(); });
  $('#video-toggle').addEventListener('click', () => { if (video.paused) void video.play().catch(syncVideo); else video.pause(); });
  document.addEventListener('visibilitychange', () => { if (document.hidden) { video.pause(); $('#repeat').checked = false; } });
  window.addEventListener('pagehide', () => { stopTimers(); video.pause(); if (state.audio) void state.audio.close().catch(()=>{}); });
  syncTheme();
  updateMotion();
  if (!reduced()) void video.play().catch(syncVideo);
})();
