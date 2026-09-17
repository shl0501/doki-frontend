/* Isolated mobile design study. Scores, targets, dialogue and assessment events are samples. */
(() => {
  'use strict';
  const designs = {
    a:{file:'a-target.html',name:'센터 하트',subtitle:'기존 스테이지 HUD에 결합',title:'원래 있던 자리 안에서.',description:'스테이지와 턴 수 바로 아래에 <strong>하트·수치·3pt 게이지</strong>를 한 줄로 넣어요. 새로 가리는 면적이 거의 없어요.',recommend:'추천 · 정보성과 영상 보존의 균형이 가장 안정적인 안.'},
    b:{file:'b-distance.html',name:'하트 캡슐',subtitle:'상단 중앙 미니 캡슐',title:'작지만 또렷하게.',description:'기존 HUD 아래에 독립된 <strong>초소형 하트 캡슐</strong>을 둬요. 점수 상승 때 캡슐만 짧게 뛰어요.',recommend:'스테이지 정보와 호감도를 시각적으로 분리한 안.'},
    c:{file:'c-checkpoints.html',name:'탑 레일',subtitle:'상단 전체 3pt 진행선',title:'화면 가장자리를 게이지로.',description:'헤더 아래 가장자리에 <strong>3pt 선 하나</strong>만 두고 수치는 작은 하트 옆에 표시해요.',recommend:'얼굴을 전혀 덮지 않으면서 진행 방향이 가장 명확한 안.'},
    d:{file:'d-finish.html',name:'좌측 하트',subtitle:'뒤로가기 아래 세로 HUD',title:'비어 있는 왼쪽 가장자리.',description:'좌측 가장자리에 하트와 짧은 세로 게이지를 둬요. <strong>얼굴 중앙과 고백 버튼</strong>을 완전히 피합니다.',recommend:'세로 영상의 빈 측면을 활용하는 게임 HUD 안.'},
    e:{file:'e-goal-ring.html',name:'우측 하트',subtitle:'고백 버튼 아래 세로 HUD',title:'오른쪽에 조용히.',description:'우측 가장자리에 28pt 하트 링을 붙여요. 평소엔 수치만, 변화가 있을 때 링이 차오릅니다.',recommend:'버튼과 같은 우측 시선 흐름을 사용하는 안.'},
    f:{file:'f-five-hearts.html',name:'다섯 하트',subtitle:'작은 하트 5칸',title:'숫자보다 감정으로.',description:'수치 대신 <strong>다섯 개의 작은 하트</strong>가 차는 모습을 보여줘요. 목표 수치는 끝에만 작게 둡니다.',recommend:'게임 느낌은 강하지만 정밀 수치의 비중은 낮춘 안.'},
    g:{file:'g-under-island.html',name:'아일랜드 라인',subtitle:'다이내믹 아일랜드 아래',title:'최상단의 빈 틈 활용.',description:'상태바와 통화 헤더 사이에 얇은 라인을 둬요. 앱 콘텐츠 영역을 거의 사용하지 않습니다.',recommend:'가장 높은 위치라 캐릭터 얼굴과 거리가 가장 먼 안.'},
    h:{file:'h-stage-ring.html',name:'스테이지 링',subtitle:'스테이지 배지 테두리 진행',title:'새 요소를 만들지 않기.',description:'기존 <strong>스테이지 배지 테두리 자체</strong>가 호감도 진행을 표현해요. 아래에는 하트 수치만 남깁니다.',recommend:'추가 UI 면적이 가장 적은 실험적인 안.'},
    i:{file:'i-bottom-thread.html',name:'자막 위 실선',subtitle:'하단 대화 영역에 결합',title:'대화와 결과를 가까이.',description:'점수가 대화의 결과라는 맥락을 살려 자막 바로 위에 얇은 선을 둬요.',recommend:'상단은 깨끗하지만 자막 사용 시 시선이 하단에 몰리는 안.'},
    j:{file:'j-corner-meter.html',name:'코너 미터',subtitle:'좌상단 ㄴ자 게이지',title:'모서리만 빌리기.',description:'좌상단 모서리를 따라 흐르는 <strong>ㄴ자 선</strong>으로 진행도를 보여줘요. 면 대신 선만 사용합니다.',recommend:'화면을 가리지 않는 대신 수치를 읽는 속도는 조금 느린 안.'},
    k:{file:'k-heart-only.html',name:'하트 단독',subtitle:'하트 색과 박동만 표시',title:'점수도 선도 최소화.',description:'평소에는 하트와 현재값만 보여주고, 변화 시에만 <strong>+점수</strong>가 짧게 나타나요.',recommend:'가림이 가장 적고 감성적이지만 목표 거리는 덜 명확한 안.'},
    l:{file:'l-dual-heart.html',name:'두 하트 거리',subtitle:'현재 하트에서 목표 하트까지',title:'목표를 향해 이동하는 하트.',description:'작은 현재 하트가 선 위를 따라 목표 하트로 접근해요. 숫자는 보조 정보로만 둡니다.',recommend:'도달하고 싶은 감각을 가장 직관적으로 보여주는 안.'},
  };
  const paths={
    back:'<path d="m15 5-7 7 7 7"/>',
    up:'<path d="M12 20V4m-6 6 6-6 6 6"/>',
    chevron:'<path d="m5 15 7-7 7 7"/>',
    captions:'<path d="M5 4h14a2 2 0 0 1 2 2v11a2 2 0 0 1-2 2h-6l-4 3v-3H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2Z"/><path d="M6 9h4m4 0h4M6 13h5m3 0h4"/>',
    mic:'<rect x="8" y="2" width="8" height="13" rx="4"/><path d="M5 10v2a7 7 0 0 0 14 0v-2m-7 9v3m-3 0h6"/>',
    wand:'<path d="m4 20 12-12 4 4L8 24m4-16 4 4M5 3v6M2 6h6m11-5v4m-2-2h4m1 14v5m-2-2.5h4"/>',
    waveform:'<path d="M3 10v4m4-8v12m5-16v20m5-17v14m4-10v6"/>',
    wifi:'<path d="M3 8a14 14 0 0 1 18 0M6 12a9 9 0 0 1 12 0m-8 4a3 3 0 0 1 4 0m-2 4h0"/>',
    heart:'<path d="M20.8 4.6a5.5 5.5 0 0 0-7.8 0L12 5.7l-1.1-1.1a5.5 5.5 0 0 0-7.8 7.8L12 21l8.8-8.6a5.5 5.5 0 0 0 0-7.8Z"/>',
    flag:'<path d="M5 22V3m0 0c5-4 9 4 15 0v11c-6 4-10-4-15 0"/>',
    check:'<path d="m5 12 4 4L19 6"/>',
    play:'<path d="m8 4 13 8-13 8Z"/>',pause:'<path d="M8 5v14M16 5v14"/>',
    arrow:'<path d="M4 12h16m-6-6 6 6-6 6"/>',
    settings:'<path d="M4 7h8m4 0h4M4 17h3m4 0h9"/><circle cx="14" cy="7" r="2"/><circle cx="9" cy="17" r="2"/>',
    close:'<path d="m6 6 12 12M6 18 18 6"/>',
  };
  const icon=name=>`<svg viewBox="0 0 24 24" aria-hidden="true">${paths[name]||paths.heart}</svg>`;
  const key=Object.hasOwn(designs,document.body.dataset.design)?document.body.dataset.design:'a';
  const design=designs[key];
  document.body.classList.add('ios-layout');
  const osReduced=matchMedia('(prefers-reduced-motion: reduce)');
  const score=()=>'<span class="current-number mono"><b data-score>62</b><small>/ <span data-goal>80</span></small></span>';
  const target=()=>`<span class="target-text">${icon('flag')}<span>목표</span><b class="mono" data-goal>80</b></span>`;
  const kicker=()=>`<span class="hud-kicker">${icon('heart')} 호감도</span>`;
  const remaining=()=>'<span class="remaining-text" data-remaining-label>목표까지 18점</span>';
  const status=()=>'<span class="status" data-state="idle">현재 확정값</span>';
  const delta=()=>'<span class="delta mono" aria-hidden="true"></span>';
  const track=()=>'<div class="track"><div class="ghost"></div><div class="fill"></div></div>';
  const pin=()=>`<div class="goal-marker"><span data-goal-icon>${icon('flag')}</span></div>`;
  const compactHud=()=>`<span class="ios-affinity-value mono">${icon('heart')}<b data-score>62</b><small>/<span data-goal>80</span></small></span><span class="ios-affinity-track"><i class="ghost"></i><i class="fill"></i><i class="ios-affinity-goal"></i></span><span class="ios-heart-dots" aria-hidden="true">${[1,2,3,4,5].map(n=>`<i style="--dot:${n}">${icon('heart')}</i>`).join('')}</span><span class="ios-mini-ring" aria-hidden="true">${icon('heart')}</span><span class="ios-goal-heart" aria-hidden="true">${icon('heart')}</span>${delta()}<span class="status" data-state="idle" hidden>현재 확정값</span>`;
  const hud={
    a:`<div class="hud-heading"><div><span class="hud-kicker">${icon('heart')} 현재 호감도</span><span class="current-number mono"><b data-score>62</b><small> / 100</small></span></div>${target()}</div><div class="track-wrap">${track()}${pin()}</div><div class="meter-scale mono"><span>0</span><span>100</span></div><div class="remaining-line">${remaining()}${status()}</div>${delta()}`,
    b:`<div class="distance-head"><div class="distance-copy"><span class="hud-kicker">목표까지</span><div class="distance-number"><b class="mono" data-distance>18</b><span data-distance-caption>점만 더</span></div></div>${target()}</div><div class="distance-track">${track()}${pin()}</div><div class="remaining-line">${score()}<span class="remaining-text" data-remaining-label>목표까지 18점</span></div>${status()}${delta()}`,
    c:`<div class="hud-heading"><div class="current-stack">${kicker()}${score()}</div>${remaining()}</div><div class="checkpoint-path">${track()}<div class="checkpoint" data-checkpoint="0.5" style="--position:50%"><small class="mono" data-checkpoint-label="0.5">40</small></div><div class="checkpoint" data-checkpoint="0.75" style="--position:75%"><small class="mono" data-checkpoint-label="0.75">60</small></div><div class="checkpoint final" data-checkpoint="1" style="--position:100%"><span data-goal-icon>${icon('flag')}</span><small>목표 <span class="mono" data-goal>80</span></small></div></div>${status()}${delta()}`,
    d:`<div class="hud-heading"><div><div class="remaining-line">${remaining()}</div>${target()}${status()}</div>${kicker()}</div><div class="vertical-meter">${track()}<div class="goal-marker"><span data-goal-icon>${icon('flag')}</span><span class="vertical-target-label">목표 <b class="mono" data-goal>80</b></span></div><b class="live-pointer mono" data-score>62</b><span class="vertical-max mono">100</span><span class="vertical-min mono">0</span></div>${delta()}`,
    e:`<div class="goal-orbit"><svg class="orbit-svg" viewBox="0 0 112 112" aria-hidden="true"><circle class="orbit-bg" cx="56" cy="56" r="50"/><circle class="orbit-ghost" cx="56" cy="56" r="50"/><circle class="orbit-fill" cx="56" cy="56" r="50"/></svg><div class="orbit-number"><span class="current-number mono"><b data-score>62</b></span><small>목표 <span class="mono" data-goal>80</span></small></div><span class="orbit-target" data-goal-icon>${icon('flag')}</span></div><div class="orbit-copy">${kicker()}${remaining()}<span class="target-text">한 바퀴면 목표 도달</span>${status()}</div>${delta()}`,
  };
  const links=drawer=>Object.entries(designs).map(([id,d])=>`<a href="${d.file}" class="${drawer?'':'concept-link'}" ${id===key?'aria-current="page"':''}>${drawer?`${id.toUpperCase()}<small>${d.name}</small>`:`<span class="letter mono">${id.toUpperCase()}</span><span><strong>${d.name}</strong><small>${d.subtitle}</small></span>${icon('arrow')}`}</a>`).join('');
  document.querySelector('#app').innerHTML=`
    <header class="masthead"><div class="masthead-left"><a class="brand" href="index.html">doki<span>labs</span></a><span class="edition">iOS CALL / AFFINITY OVERLAY STUDY</span></div><a class="original-link" href="../a-arcade.html">이전 웹 시안 ↗</a><span class="lab-tag">iOS 코드 기반 HTML 시안</span></header>
    <div class="mobile-lab-bar"><span>iOS 통화 UI · 시안 ${key.toUpperCase()}</span><button id="open-settings-mobile">${icon('settings')} 시안 설정</button></div>
    <main class="studio"><section class="intro"><span class="eyebrow">iOS VIDEO CALL / SAME SCREEN</span><h1>영상은 온전히,<br><span>목표는 가장자리에.</span></h1><p>기존 스테이지·턴 수·고백 버튼과<br>자막 카드·하단 입력 바는 그대로.<br>호감도는 상단 엣지 레일 안에서만 움직여요.</p><nav class="concept-nav" aria-label="모바일 목표형 시안">${links(false)}</nav><p class="intro-note"><strong>VideoCallView.swift 기준.</strong><br>앱에 캐시된 실제 통화 대기 영상 사용.<br>수치·목표·대사·턴 수는 샘플입니다.<br>스테이지 판정과는 연결하지 않았어요.</p><p class="ios-reference"><strong>비워 둔 영역</strong><br>캐릭터 얼굴과 몸 / 대화 자막 상단<br>입력 바 주변 / 화면 중앙 전체<br>점수 변화와 도달 효과도 상단에서만 표시</p></section>
    <section class="preview" aria-label="iOS 통화 화면 기반 호감도 미리보기"><div class="preview-label"><span>iOS / VideoCallView</span><span>CONCEPT ${key.toUpperCase()} · ${design.name}</span></div><div class="phone"><div class="phone-screen design-${key}" id="phone-screen"><div class="video-fallback"></div><video class="portrait" id="portrait" src="ios-call-idle.mp4" poster="ios-call-poster.jpg" muted loop playsinline preload="metadata" aria-label="앱에 캐시된 이하은 실제 통화 대기 영상"></video>
    <div class="ios-system-bar" aria-hidden="true"><span>9:41</span><div class="ios-island"></div><span class="ios-system-right">${icon('wifi')}<i class="ios-battery"></i></span></div>
    <header class="ios-header"><button class="ios-back" id="ios-back" aria-label="뒤로가기">${icon('back')}</button><div class="ios-stage"><span class="ios-stage-name">스테이지 1</span><div class="ios-stage-row"><b class="ios-turns" id="ios-turns">3/10</b></div></div><button class="ios-confess" id="ios-confess">${icon('heart')} 고백하기</button></header><div class="goal-hud hud-${key}" role="meter" aria-label="샘플 호감도, 목표 80점" aria-valuemin="0" aria-valuemax="100" aria-valuenow="62" aria-valuetext="현재 62점, 목표 80점, 18점 남음">${compactHud()}</div>
    <div class="goal-burst" aria-hidden="true">${icon('check')}<span><b>목표 호감도 도달</b><small>샘플 목표 <span data-goal>80</span> · 통화는 계속돼요</small></span></div>
    <div class="ios-bottom" id="ios-bottom"><section class="ios-subtitles" id="ios-subtitles"><button class="ios-expand" id="history-toggle" aria-label="이번 턴 대화 펼치기" aria-expanded="false"><span>${icon('chevron')}</span></button><div class="ios-history" id="ios-history" hidden></div><button class="ios-subtitle-card" id="subtitle-card" aria-label="대화 내용 펼치기"><span class="speaker" id="speaker">이하은</span><p id="dialogue">너랑 얘기하다 보니 시간이 금방 가네.</p></button></section><div class="ios-speech-indicator" id="ios-speech-indicator" hidden>${icon('waveform')} 말하는 중</div><div class="ios-empty-hint"></div><form class="ios-inputbar" id="ios-composer"><div class="ios-input-tools"><button type="button" class="ios-tool ios-captions" id="ios-captions" aria-label="자막 끄기" aria-pressed="true">${icon('captions')}</button><button type="button" class="ios-tool ios-mic" id="ios-mic" aria-label="마이크 상태 미리보기" aria-pressed="false">${icon('mic')}</button><button type="button" class="ios-tool" id="ios-actions" aria-label="행동">${icon('wand')}</button></div><textarea class="ios-input" id="ios-input" placeholder="메시지 입력..." rows="1" aria-label="메시지 입력"></textarea><button type="submit" class="ios-send" id="ios-send" aria-label="메시지 보내기" disabled>${icon('up')}</button></form></div><div class="ios-home-indicator" aria-hidden="true"></div></div></div></section>
    <aside class="settings-home" id="settings-home"><div class="settings-panel" id="settings-panel"><p class="eyebrow">${key.toUpperCase()} / ${design.name}</p><h2>${design.title}</h2><p class="description">${design.description}</p><p class="recommend">${design.recommend}</p>
    <label class="settings-check"><input type="checkbox" id="hud-visible" checked>새 호감도 게이지 보이기</label><p class="fine-print">끄면 호감도를 추가하기 전 iOS 구성이 보여요.</p><div class="ios-lab-actions"><button id="video-toggle" aria-label="통화 영상 재생" aria-pressed="false">영상 재생</button><button id="open-settings">시안 설정</button><button id="phone-reset">처음부터</button><button id="phone-goal">도달 장면</button></div>
    <section class="section"><h3 class="section-title">장면으로 확인하기 <small>샘플 데이터</small></h3><div class="scene-buttons"><button class="scene-button" data-scene="start">일반 상태<span data-scene-label="start">62 / 목표 80</span></button><button class="scene-button" data-scene="near">목표 직전<span>목표까지 4점</span></button><button class="scene-button primary" data-scene="reach">도달 순간 재생<span>한 턴 뒤 목표선 통과</span></button><button class="scene-button" data-scene="drop">다시 미달하면?<span>목표 아래로 −6</span></button></div><button class="auto-demo" id="auto-demo"><span>목표까지 3턴 연속 재생</span>${icon('arrow')}</button><button class="play-turn" id="play">${icon('play')}<span>대화 +8 재생</span></button><div class="turn-status"><span class="turn-state"><i></i><span id="turn-state">대화 한 턴을 재생해 보세요</span></span><span class="mono" id="turn-delta">SAMPLE +8</span></div><p class="fine-print" id="auto-path">62 → 70 → 76 → 80 · 샘플 시퀀스</p></section>
    <section class="section"><h3 class="section-title">대화 한 턴의 변화량</h3><div class="delta-buttons" role="group" aria-label="샘플 변화량">${[8,4,0,-6].map(n=>`<button class="delta-button mono" data-delta="${n}" aria-pressed="${n===8}">${n>0?'+':n===0?'±':'−'}${Math.abs(n)}</button>`).join('')}</div><label class="setting-row" for="goal-setting"><span>샘플 목표</span><select id="goal-setting"><option value="60">60점</option><option value="80" selected>80점</option><option value="90">90점</option></select></label><label class="setting-row" for="score-setting"><span>현재 점수</span><output id="score-output" class="mono" for="score-setting">62</output></label><input id="score-setting" class="range" type="range" min="0" max="100" value="62" aria-label="현재 샘플 호감도"><label class="setting-row" for="latency"><span>평가 수신</span><select id="latency"><option value="normal">일반</option><option value="late">답변 뒤 늦게 도착</option><option value="error">실패 · 점수 유지</option></select></label><label class="settings-check"><input id="reduced" type="checkbox" ${osReduced.matches?'checked':''}>모션 최소화</label></section>
    <div class="event-summary"><strong id="event-title">목표까지 18점</strong><p id="event-detail">내 말 → 캐릭터 답변 → 확정값 반영.<br>목표선은 움직이지 않아요.</p><button class="retry" id="retry" hidden>평가 다시 수신하기</button></div><p class="fine-print">목표 도달은 이 시안의 표시 상태예요.<br>스테이지 성공·보상·통화 종료와 연결하지 않았어요. 기본 소리 효과는 없어요.</p></div></aside></main>
    <footer class="footer"><span>MOBILE GOAL HUD / 2026.09 / DOKILABS</span><span>샘플 점수·목표·대사 / 기존 캐릭터 미디어 / API 호출·과금 없음</span></footer>
    <dialog class="drawer" id="settings-dialog" aria-labelledby="drawer-title"><div class="drawer-head"><span id="drawer-title">iOS 통화 화면 · 샘플 설정</span><button class="drawer-close" id="close-settings" aria-label="설정 닫기">${icon('close')}</button></div><nav class="drawer-nav" aria-label="다른 모바일 시안">${links(true)}</nav><div id="drawer-slot"></div></dialog>
    <dialog class="ios-alert" id="ios-alert" aria-labelledby="ios-alert-title"><div class="ios-alert-content"><h2 id="ios-alert-title"></h2><p id="ios-alert-body"></p><small>HTML 시안 · 실제 API 요청 없음</small></div><div class="ios-alert-buttons"><button id="ios-alert-cancel">취소</button><button id="ios-alert-confirm"></button></div></dialog>
    <dialog class="ios-sheet" id="ios-action-sheet" aria-labelledby="ios-action-title"><header class="ios-sheet-head"><h2 id="ios-action-title">행동</h2><button id="ios-actions-close" class="ios-sheet-close" aria-label="행동 닫기">${icon('close')}</button></header><div class="ios-sheet-body">${icon('wand')}<h3>행동 시트 배치 미리보기</h3><p>이 시안에서는 실제 행동 목록과<br>구매·재생 API를 연결하지 않았어요.</p></div></dialog><div class="sr-only" id="announcement" role="status" aria-live="polite" aria-atomic="true"></div>`;

  const $=selector=>document.querySelector(selector), $$=selector=>document.querySelectorAll(selector);
  const screen=$('#phone-screen'),video=$('#portrait'),panel=$('#settings-panel'),dialog=$('#settings-dialog');
  const state={score:62,committed:62,goal:80,delta:8,busy:false,generation:0,seq:0,turn:null,timers:new Set(),raf:0,auto:false,queue:[],applied:new Set(),usedTurns:3,history:[],captions:true,expanded:false,speaking:false};
  const reduced=()=>$('#reduced').checked||osReduced.matches;
  const clamp=n=>Math.max(0,Math.min(100,n));
  const announce=text=>{$('#announcement').textContent=text;};
  const signed=n=>n>0?`+${n}`:n<0?`−${Math.abs(n)}`:'±0';
  function later(fn,ms){const generation=state.generation;const id=setTimeout(()=>{state.timers.delete(id);if(generation===state.generation)fn();},ms);state.timers.add(id);return id;}
  function cancelTimers(){state.generation++;state.timers.forEach(clearTimeout);state.timers.clear();cancelAnimationFrame(state.raf);}
  function setStatus(text,status='idle'){$('.status').textContent=text;$('.status').dataset.state=status;}
  function summary(title,detail){$('#event-title').textContent=title;$('#event-detail').textContent=detail;}
  function paint(next,ghost=next){
    state.score=clamp(next);
    const display=Math.round(state.score),remaining=Math.max(0,state.goal-display),reached=display>=state.goal;
    screen.style.setProperty('--score',state.score);screen.style.setProperty('--ghost',ghost);
    screen.style.setProperty('--goal',state.goal);screen.style.setProperty('--progress',Math.min(100,state.score/state.goal*100));screen.style.setProperty('--ghost-progress',Math.min(100,ghost/state.goal*100));
    screen.classList.toggle('is-achieved',reached);screen.classList.toggle('is-near',remaining>0&&remaining<=8);
    $$('[data-score]').forEach(el=>{el.textContent=String(display);});
    $$('[data-goal]').forEach(el=>{el.textContent=String(state.goal);});
    $$('[data-remaining-label]').forEach(el=>{el.textContent=reached?'목표 도달':remaining<=8?`${remaining}점만 더`:`목표까지 ${remaining}점`;});
    if($('[data-distance]')){$('[data-distance]').textContent=reached?'도달':String(remaining);$('[data-distance-caption]').textContent=reached?`목표 ${state.goal}`:'점만 더';}
    $$('[data-checkpoint]').forEach(el=>el.classList.toggle('is-lit',display>=Math.round(state.goal*Number(el.dataset.checkpoint))));
    $$('[data-checkpoint-label]').forEach(el=>{el.textContent=String(Math.round(state.goal*Number(el.dataset.checkpointLabel)));});
    $$('.ios-heart-dots i').forEach((el,index)=>el.classList.toggle('is-filled',state.score/state.goal>=(index+1)/5));
    $$('[data-goal-icon]').forEach(el=>{const iconState=reached?'check':'flag';if(el.dataset.icon!==iconState){el.innerHTML=icon(iconState);el.dataset.icon=iconState;}});
    $('#score-output').value=String(display);$('#score-setting').value=String(display);
  }
  function syncAria(){const n=Math.round(state.score);$('.goal-hud').setAttribute('aria-valuenow',String(n));$('.goal-hud').setAttribute('aria-label',`샘플 호감도, 목표 ${state.goal}점`);$('.goal-hud').setAttribute('aria-valuetext',`현재 ${n}점, 목표 ${state.goal}점, ${n>=state.goal?'목표 도달':`${state.goal-n}점 남음`}`);}
  function syncDelta(){
    $$('[data-delta]').forEach(el=>el.setAttribute('aria-pressed',String(Number(el.dataset.delta)===state.delta)));
    $('#turn-delta').textContent=`SAMPLE ${signed(state.delta)}`;
    if(!state.busy)$('#play span').textContent=`대화 ${signed(state.delta)} 재생`;
  }
  function setBusy(busy){state.busy=busy;$('#play').disabled=busy||state.usedTurns>=10;$$('.delta-button, #goal-setting, #score-setting, #latency').forEach(el=>{el.disabled=busy;});$('#play span').textContent=busy?'캐릭터의 답변을 기다리는 중…':`대화 ${signed(state.delta)} 재생`;syncNative();}
  function syncAuto(){const active=state.auto;$('#auto-demo').classList.toggle('is-playing',active);$('#auto-demo span').textContent=active?'연속 재생 멈추기':'목표까지 3턴 연속 재생';}
  function syncGoalOptions(){
    const start=state.goal-18;
    $('#auto-path').textContent=`${start} → ${start+8} → ${start+14} → ${state.goal} · 샘플 시퀀스`;
    $('[data-scene-label=start]').textContent=`${start} / 목표 ${state.goal}`;
  }
  function reset(value=state.goal-18){
    cancelTimers();state.turn=null;state.auto=false;state.queue=[];state.committed=clamp(value);
    state.usedTurns=3;state.expanded=false;state.speaking=false;seedHistory();$('#ios-input').value='';
    screen.classList.remove('is-scoring','is-negative','is-neutral','celebrate');
    paint(state.committed);syncAria();setBusy(false);syncAuto();syncDelta();syncGoalOptions();
    $('#speaker').textContent='이하은';$('#speaker').classList.remove('from-me');$('#dialogue').textContent='너랑 얘기하다 보니 시간이 금방 가네.';
    $('#turn-state').textContent='대화 한 턴을 재생해 보세요';$('#retry').hidden=true;
    setStatus('현재 확정값');
    const left=Math.max(0,state.goal-state.committed);
    summary(left?`목표까지 ${left}점`:'현재 목표 충족','내 말 → 캐릭터 답변 → 확정값 반영. 목표 도달은 통화 종료나 스테이지 성공이 아니에요.');
  }
  const sampleReply=delta=>delta<0?['잠깐, 내 얘기 먼저 들어 봐.','나도 하고 있던 이야기를 마저 하고 싶어.']:delta===0?['오늘은 집에서 쉬었어.','그랬구나. 가끔은 그런 하루도 좋지.']:['너랑 얘기하는 이 시간이 좋아.','나도. 다음에도 이렇게 편하게 얘기하자.'];
  function run(delta=state.delta,userText=null){
    if(state.busy||state.usedTurns>=10)return;
    cancelTimers();screen.classList.remove('is-scoring','is-negative','is-neutral','celebrate');$('#retry').hidden=true;
    state.delta=delta;syncDelta();
    const turn={id:++state.seq,from:state.committed,to:clamp(state.committed+delta),goal:state.goal,replyEnded:false,received:false,applied:false,failed:false};
    state.turn=turn;state.usedTurns++;setBusy(true);paint(turn.from);setStatus('대화 중 · 점수 유지');
    const [user,reply]=sampleReply(delta),mode=$('#latency').value;
    setNativeMessage(true,userText||user);$('#turn-state').textContent='내 말 · 아직 점수는 그대로';
    summary('대화 중 · 현재값 유지',`현재 ${turn.from}, 목표 ${turn.goal}. 평가가 먼저 와도 답변이 끝나기 전에는 올리지 않아요.`);
    announce('샘플 대화를 시작합니다. 점수는 답변이 끝난 뒤 반영합니다.');
    later(()=>{setNativeMessage(false,reply);$('#turn-state').textContent='캐릭터의 답변 재생 중';setStatus('답변 재생 중');},650);
    later(()=>{
      turn.replyEnded=true;
      if(!turn.received){setStatus('호감도 반영 대기','pending');$('#turn-state').textContent='답변 종료 · 점수 수신 대기';summary('답변은 끝났고, 평가를 기다려요',`기존 ${turn.from}점을 유지해요. 수신 전에는 목표 도달 효과도 재생하지 않아요.`);}
      apply(turn);
    },2200);
    later(()=>{
      if(mode==='error'){
        turn.failed=true;state.auto=false;state.queue=[];syncAuto();setBusy(false);setStatus('평가 지연 · 점수 유지','error');
        $('#turn-state').textContent='평가 수신 실패 · 이전 점수 유지';$('#retry').hidden=false;
        summary('평가 수신 실패',`${turn.from}점 유지. 실패를 0점이나 감점으로 처리하지 않아요.`);announce(`평가 수신 실패. 호감도 ${turn.from}점을 유지합니다.`);
      }else receive(turn);
    },mode==='normal'?1250:3600);
  }
  function receive(turn){
    if(state.turn!==turn||turn.received)return;
    turn.received=true;
    if(!turn.replyEnded){setStatus('평가 수신 · 답변 뒤 반영');summary('샘플 확정값 수신',`확정값 ${turn.to}를 받았지만 답변 재생이 끝날 때까지 ${turn.from}점을 유지해요.`);}
    apply(turn);
  }
  function apply(turn){
    if(state.turn!==turn||turn.applied||state.applied.has(turn.id)||!turn.replyEnded||!turn.received)return;
    turn.applied=true;state.applied.add(turn.id);if(state.applied.size>100)state.applied.delete(state.applied.values().next().value);
    const change=turn.to-turn.from,crossed=turn.from<turn.goal&&turn.to>=turn.goal;
    $('.delta').textContent=change===0?'변화 없음':signed(change);
    screen.classList.add('is-scoring');screen.classList.toggle('is-negative',change<0);screen.classList.toggle('is-neutral',change===0);
    setStatus(change===0?'변화 없음':`이번 대화 ${signed(change)}`);
    $('#turn-state').textContent=change===0?'이번 대화 · 점수 변화 없음':'확정된 호감도 반영 중';
    const started=performance.now(),duration=reduced()||change===0?0:720,generation=state.generation;
    function frame(now){
      if(state.generation!==generation)return;
      const t=duration===0||reduced()?1:Math.min(1,(now-started)/duration);
      const eased=key==='c'&&change>0?Math.floor(t*8)/8:1-Math.pow(1-t,3);
      paint(t===1?turn.to:turn.from+change*eased,change>=0||t===1?turn.to:turn.from);
      if(t<1){state.raf=requestAnimationFrame(frame);return;}
      state.committed=turn.to;syncAria();setBusy(false);
      const left=Math.max(0,turn.goal-turn.to);
      $('#turn-state').textContent=left?`목표까지 ${left}점 · 대화는 계속돼요`:'목표 도달 · 통화는 계속돼요';
      summary(`${turn.from} → ${turn.to} (${signed(change)})`,left?`목표 ${turn.goal}까지 ${left}점. 목표선은 그대로, 현재값만 움직여요.`:`샘플 목표 ${turn.goal} 도달. 실제 통화 종료·보상·스테이지 판정은 실행하지 않아요.`);
      if(crossed){screen.classList.add('celebrate');later(()=>screen.classList.remove('celebrate'),1900);}
      announce(`호감도 ${turn.to}점. ${left?`목표까지 ${left}점`:'샘플 목표 도달'}.`);
      later(()=>screen.classList.remove('is-scoring'),1000);
      if(state.auto){
        if(state.queue.length)later(()=>{if(state.auto&&!state.busy)run(state.queue.shift());},1250);
        else{state.auto=false;syncAuto();}
      }
    }
    state.raf=requestAnimationFrame(frame);
  }
  function scene(name){
    closeSettings();
    if(name==='near'){reset(state.goal-4);state.delta=4;syncDelta();}
    else if(name==='reach'){reset(state.goal-4);run(4);}
    else if(name==='drop'){reset(state.goal+2);run(-6);}
    else{reset();state.delta=8;syncDelta();}
  }
  $('#play').addEventListener('click',()=>run());
  $('#phone-reset').addEventListener('click',()=>{reset();state.delta=8;syncDelta();});
  $('#phone-goal').addEventListener('click',()=>scene('reach'));
  $$('[data-scene]').forEach(el=>el.addEventListener('click',()=>scene(el.dataset.scene)));
  $$('[data-delta]').forEach(el=>el.addEventListener('click',()=>{state.delta=Number(el.dataset.delta);syncDelta();}));
  $('#auto-demo').addEventListener('click',()=>{
    closeSettings();
    if(state.auto){state.auto=false;state.queue=[];syncAuto();return;}
    reset();$('#latency').value='normal';state.auto=true;state.queue=[6,4];syncAuto();run(8);
  });
  $('#goal-setting').addEventListener('change',event=>{const next=Number(event.target.value);if(![60,80,90].includes(next))return;state.goal=next;reset(state.committed);});
  $('#score-setting').addEventListener('input',event=>reset(Number(event.target.value)));
  $('#retry').addEventListener('click',()=>{
    const turn=state.turn;if(!turn||!turn.failed||turn.applied||state.busy)return;
    closeSettings();$('#retry').hidden=true;setBusy(true);setStatus('평가 다시 수신 중','pending');
    later(()=>receive(turn),600);
  });
  let restoreFocus=null;
  function openSettings(event){restoreFocus=event?.currentTarget||$('#open-settings-mobile');$('#drawer-slot').append(panel);dialog.showModal();$('#close-settings').focus();}
  function closeSettings(){if(dialog.open)dialog.close();}
  dialog.addEventListener('close',()=>{$('#settings-home').append(panel);if(restoreFocus instanceof HTMLElement)restoreFocus.focus({preventScroll:true});});
  $('#open-settings').addEventListener('click',openSettings);$('#open-settings-mobile').addEventListener('click',openSettings);$('#close-settings').addEventListener('click',closeSettings);
  dialog.addEventListener('click',event=>{if(event.target===dialog){const r=dialog.getBoundingClientRect();if(event.clientX<r.left||event.clientX>r.right||event.clientY<r.top||event.clientY>r.bottom)closeSettings();}});
  function syncVideo(){$('#video-toggle').textContent=video.paused?'영상 재생':'영상 정지';$('#video-toggle').setAttribute('aria-label',video.paused?'영상 재생':'영상 일시 정지');$('#video-toggle').setAttribute('aria-pressed',String(!video.paused));}
  video.addEventListener('play',syncVideo);video.addEventListener('pause',syncVideo);
  video.addEventListener('error',()=>{summary('통화 영상 로딩 실패','같은 통화 영상의 정지 프레임으로 표시하고 있어요.');syncVideo();});
  $('#video-toggle').addEventListener('click',()=>{if(video.paused)void video.play().catch(syncVideo);else video.pause();});
  function syncMotion(){document.body.dataset.reduced=String(reduced());if(reduced())video.pause();}
  $('#reduced').addEventListener('change',syncMotion);osReduced.addEventListener('change',syncMotion);
  document.addEventListener('visibilitychange',()=>{if(document.hidden){video.pause();state.auto=false;state.queue=[];syncAuto();}});
  window.addEventListener('pagehide',()=>{cancelTimers();video.pause();});
  function seedHistory(){
    state.history=[{fromMe:true,text:'오늘은 어땠어?'},{fromMe:false,text:'카페에서 잠깐 쉬고 있었어.'},{fromMe:true,text:'가끔은 그런 시간도 필요하지.'},{fromMe:false,text:'응, 잠깐이어도 마음이 편안해져.'},{fromMe:true,text:'너랑 대화하는 이 시간이 좋아.'},{fromMe:false,text:'너랑 얘기하다 보니 시간이 금방 가네.'}];
  }
  function renderHistory(){
    const list=$('#ios-history'),atBottom=list.scrollHeight-list.scrollTop-list.clientHeight<24,oldTop=list.scrollTop;
    list.replaceChildren(...state.history.map(message=>{const card=document.createElement('div');card.className='ios-message-card';const name=document.createElement('span');name.className='speaker'+(message.fromMe?' from-me':'');name.textContent=message.fromMe?'나':'이하은';const text=document.createElement('p');text.textContent=message.text;card.append(name,text);return card;}));
    list.scrollTop=atBottom?list.scrollHeight:oldTop;
  }
  function syncNative(){
    $('#ios-turns').textContent=`${state.usedTurns}/10`;$('#ios-turns').classList.toggle('warning',10-state.usedTurns<=3);
    $('#ios-confess').disabled=state.busy||state.usedTurns>=10;
    $('#ios-send').disabled=!$('#ios-input').value.trim()||state.usedTurns>=10;
    $('#ios-input').disabled=state.usedTurns>=10;$('#ios-input').placeholder=state.usedTurns>=10?'10턴을 모두 썼어요 · 고백만 남았어요':'메시지 입력...';
    $('#ios-subtitles').hidden=!state.captions;$('#ios-captions').setAttribute('aria-pressed',String(state.captions));$('#ios-captions').setAttribute('aria-label',state.captions?'자막 끄기':'자막 켜기');
    $('#ios-speech-indicator').hidden=!state.speaking;$('#ios-mic').setAttribute('aria-pressed',String(state.speaking));
    $('#ios-history').hidden=!state.expanded;$('#subtitle-card').hidden=state.expanded;
    $('#history-toggle').setAttribute('aria-expanded',String(state.expanded));$('#history-toggle').setAttribute('aria-label',state.expanded?'이번 턴 대화 접기':'이번 턴 대화 펼치기');$('#history-toggle svg').style.transform=state.expanded?'rotate(180deg)':'';
  }
  function setNativeMessage(fromMe,text){state.history.push({fromMe,text});$('#speaker').textContent=fromMe?'나':'이하은';$('#speaker').classList.toggle('from-me',fromMe);$('#dialogue').textContent=text;renderHistory();}
  function toggleHistory(){state.expanded=!state.expanded;renderHistory();syncNative();if(state.expanded)$('#ios-history').scrollTop=$('#ios-history').scrollHeight;}
  $('#history-toggle').addEventListener('click',toggleHistory);$('#subtitle-card').addEventListener('click',toggleHistory);
  $('#ios-captions').addEventListener('click',()=>{state.captions=!state.captions;syncNative();});
  $('#ios-mic').addEventListener('click',()=>{state.speaking=!state.speaking;syncNative();announce('마이크 버튼의 표시 상태만 바꿉니다. 실제 녹음은 하지 않습니다.');});
  $('#ios-input').addEventListener('focus',()=>screen.classList.add('is-input-focused'));
  $('#ios-input').addEventListener('blur',()=>screen.classList.remove('is-input-focused'));
  $('#ios-input').addEventListener('input',()=>{const input=$('#ios-input');input.style.height='44px';input.style.height=Math.max(44,Math.min(118,input.scrollHeight))+'px';syncNative();});
  function submitNative(event){
    event.preventDefault();const text=$('#ios-input').value.trim();if(!text||state.usedTurns>=10)return;
    if(state.busy){if(state.turn?.received)state.committed=state.turn.to;state.auto=false;state.queue=[];syncAuto();state.busy=false;}
    $('#ios-input').value='';$('#ios-input').style.height='44px';run(state.delta,text);syncNative();
  }
  $('#ios-composer').addEventListener('submit',submitNative);
  $('#ios-input').addEventListener('keydown',event=>{if(event.key==='Enter'&&!event.shiftKey&&!event.isComposing)submitNative(event);});
  screen.addEventListener('pointerdown',event=>{if(!event.target.closest('button, textarea, input, dialog'))$('#ios-input').blur();});
  $('#hud-visible').addEventListener('change',()=>screen.classList.toggle('hud-hidden',!$('#hud-visible').checked));
  const nativeAlert=$('#ios-alert');let alertAction=()=>{},nativeTrigger=null;
  function presentAlert(title,body,confirm,action,destructive=false){nativeTrigger=document.activeElement;$('#ios-alert-title').textContent=title;$('#ios-alert-body').textContent=body;$('#ios-alert-confirm').textContent=confirm;$('#ios-alert-confirm').classList.toggle('destructive',destructive);alertAction=action;nativeAlert.showModal();$('#ios-alert-cancel').focus();}
  $('#ios-back').addEventListener('click',()=>presentAlert('통화에서 나갈까요?','지금 나가면 이번 도전은 여기서 끝나고, 쓴 도전은 돌아오지 않아요. 이어서 하려면 처음부터 다시 도전해야 해요.','나가기',()=>reset(),true));
  $('#ios-confess').addEventListener('click',()=>presentAlert('고백할까요?','이번 통화에서 한 번만 시도할 수 있어요.','고백하기',()=>summary('고백 버튼 UI 확인','원래 iOS 확인창까지 재현했어요. 이 시안은 통화 종료나 판정 API를 호출하지 않아요.')));
  $('#ios-alert-cancel').addEventListener('click',()=>nativeAlert.close());$('#ios-alert-confirm').addEventListener('click',()=>{nativeAlert.close();alertAction();});nativeAlert.addEventListener('close',()=>{if(nativeTrigger instanceof HTMLElement)nativeTrigger.focus({preventScroll:true});});
  $('#ios-actions').addEventListener('click',()=>{$('#ios-action-sheet').showModal();$('#ios-actions-close').focus();});$('#ios-actions-close').addEventListener('click',()=>$('#ios-action-sheet').close());$('#ios-action-sheet').addEventListener('close',()=>$('#ios-actions').focus({preventScroll:true}));
  const bottomObserver=new ResizeObserver(()=>screen.style.setProperty('--native-bottom-height',`${$('#ios-bottom').getBoundingClientRect().height}px`));bottomObserver.observe($('#ios-bottom'));
  seedHistory();renderHistory();paint(62);syncAria();syncGoalOptions();syncMotion();syncNative();
  if(!reduced())void video.play().catch(syncVideo);
})();
