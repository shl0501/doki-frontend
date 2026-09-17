(() => {
  const concepts = [
    ['A','센터 마이크로','턴 수 아래 하트와 짧은 선'],
    ['B','턴 인라인','3/10 옆에 바로 결합'],
    ['C','센터 헤어라인','수치 아래 1px 선'],
    ['D','하트 투 하트','현재 하트에서 목표 하트까지'],
    ['E','하트 포인터','선 위에서 하트가 이동'],
    ['F','숫자 생략','하트와 진행선만 표시'],
    ['G','아일랜드 라인','상태바와 헤더 사이'],
    ['H','배지 언더라인','스테이지 배지 하단에 결합'],
    ['I','양방향 충전','중앙에서 양옆으로 차는 선'],
    ['J','목표 점 하나','하트와 끝점만 남긴 선'],
    ['K','하트 단독','하트와 현재 수치만 표시'],
    ['L','두 하트 거리','목표 하트까지 남은 간격 강조'],
  ];
  const heart='<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M20.8 4.6a5.5 5.5 0 0 0-7.8 0L12 5.7l-1.1-1.1a5.5 5.5 0 0 0-7.8 7.8L12 21l8.8-8.6a5.5 5.5 0 0 0 0-7.8Z"/></svg>';
  const meter=(letter)=>`<div class="affinity affinity-${letter.toLowerCase()}"><span class="value">${heart}<b>62</b><small>/80</small></span><span class="bar"><i></i><em></em></span><span class="hearts">${heart.repeat(5)}</span><span class="ring">${heart}</span><span class="goal">${heart}</span><strong class="gain">+8</strong></div>`;
  const phone=(letter)=>`<div class="phone concept-${letter.toLowerCase()}" tabindex="0" role="button" aria-label="${letter}안 점수 상승 재생"><div class="screen"><div class="status"><b>9:41</b><i></i><span>●●●  ◉  ▰</span></div><div class="call-head"><button>‹</button><div class="stage"><b>스테이지 1</b><span>3/10</span></div><button class="confess">${heart} 고백하기</button></div>${meter(letter)}<div class="subtitle"><small>이하은</small><p>너랑 얘기하다 보니 시간이 금방 가네.</p></div><div class="controls"><button>▤</button><button>♩</button><button>✦</button><span>메시지 입력...</span><button>↑</button></div><i class="home"></i></div></div>`;
  document.querySelector('#gallery').innerHTML=concepts.map(([letter,name,desc])=>`<article><header><span>${letter}</span><div><h2>${name}</h2><p>${desc}</p></div></header>${phone(letter)}</article>`).join('');
  document.querySelectorAll('.phone').forEach(phone=>{
    const play=()=>{phone.classList.remove('animate');void phone.offsetWidth;phone.classList.add('animate');setTimeout(()=>phone.classList.remove('animate'),1600)};
    phone.addEventListener('click',play);phone.addEventListener('keydown',e=>{if(e.key==='Enter'||e.key===' '){e.preventDefault();play();}});
  });
})();
