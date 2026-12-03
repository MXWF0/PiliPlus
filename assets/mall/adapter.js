(function installMallAdapter() {
  'use strict';
  if (window.top !== window || !['https://mall.bilibili.com', 'https://show.bilibili.com'].includes(location.origin)) return;
  if (window.__piliMallAdapter) return;
  // History notifications can arrive before the new document has a body.
  if (!document.body) {
    if (!window.__piliMallAdapterPending) {
      window.__piliMallAdapterPending = true;
      document.addEventListener('DOMContentLoaded', () => {
        window.__piliMallAdapterPending = false;
        installMallAdapter();
      }, {once: true});
    }
    return;
  }

  const isMall = location.origin === 'https://mall.bilibili.com';
  const bridgeToken = typeof piliMallBridgeToken === 'string' ? piliMallBridgeToken : null;
  const routerPaths = new Set(['/neul/index.html', '/neul-next/index.html']);
  const query = () => new URLSearchParams(location.search);
  const pageParameter = (params = query()) => params.get('page')?.toLowerCase() ?? '';
  const genericLanding = () => isMall && location.pathname === '/neul-next/index.html' && !pageParameter();
  const isAccount = () => isMall && routerPaths.has(location.pathname) && pageParameter() === 'box_me';
  const aftersalePages = new Set(['aftersale_list', 'aftersale_listrefund', 'aftersale_aftersalelist', 'aftersale_detail', 'aftersale_detailrefund']);
  const receiving = () => (query().get('hashstatus') ?? query().get('status')) === '3';
  let config = {width: 0, bottom: 0};
  let landingFamily = null, reportedLanding = null;
  const mallTicketDetails = new Set(['/neul-next/ticket-renovation/detail.html', '/neul-next/ticket/detail.html', '/mall-dayu/neul-next/ticket/detail.html']);
  const isMallTicketDetail = () => mallTicketDetails.has(location.pathname) && !!new URLSearchParams(location.search).get('id');
  const isElectronicTicket = () => {
    const path = location.pathname.toLowerCase();
    return isMall
      ? ['/neul-next/ticket/eticket.html', '/mall-dayu/neul-next/ticket/eticket.html'].includes(path) ||
        (routerPaths.has(location.pathname) && pageParameter() === 'ticket_eticket')
      : path === '/m/platform/eticket.html';
  };
  const legacyPages = new Set(['/', '/index.html', '/category.html', '/list.html', '/newlist.html', '/detail.html', '/orderlist.html', '/orderdetail.html', '/addresslist.html', '/couponlist.html', '/neul-next/ticket/home.html', '/neul-next/ticket/movieHome.html', '/neul-next/ticket/collection.html', '/neul-next/ticket/eTicket.html']);
  const routerPages = new Set(['mall_cart', 'box_me', 'flow_searchresult', ...aftersalePages]);
  const ticketPages = new Set(['/platform/home.html', '/platform/search.html', '/platform/detail.html', '/m/platform/home.html', '/m/platform/search.html', '/m/platform/detail.html', '/h5/detail.html', '/m/platform/eticket.html']);
  const shellMatches = () => config.shell?.href?.split('#', 1)[0] === location.href.split('#', 1)[0];
  const shellFamily = () => shellMatches() ? config.shell.family : null;
  const recognized = () => isElectronicTicket() || (isMall ? legacyPages.has(location.pathname) || isMallTicketDetail() ||
    (genericLanding() && landingFamily != null) ||
    (routerPaths.has(location.pathname) && (routerPages.has(pageParameter()) || shellFamily() != null)) ||
    (location.pathname === '/neul-next/detailuniversal/detail.html' && pageParameter() === 'detailuniversal_detail') : ticketPages.has(location.pathname));
  if (!recognized() && !(isMall && routerPaths.has(location.pathname))) return;

  const root = document.documentElement;
  const style = document.createElement('style');
  style.id = 'piliplus-mall-adapter';
  style.textContent = `
    html[data-pp-mall] [data-pp-nav], html[data-pp-mall] [data-pp-nav-spacer],
    html[data-pp-mall] [data-pp-promotion], html[data-pp-mall] [data-pp-promotion-row],
    html[data-pp-mall] [data-pp-shell-header], html[data-pp-mall] [data-pp-shell-spacer] { display:none!important; }
    html[data-pp-mall] [data-pp-raised] { bottom:max(var(--pp-original-bottom),var(--pp-overlay))!important; }
    html[data-pp-mall] [data-pp-ticket-modal] { height:calc(100% - var(--pp-overlay))!important; }
    html[data-pp-mall] [data-pp-search-filter], html[data-pp-mall] [data-pp-search-filter] .filter-board,
    html[data-pp-mall] [data-pp-search-filter] .board-wrapper { max-height:calc(100vh - var(--pp-overlay))!important; }
    html[data-pp-mall] [data-pp-scroll] { padding-bottom:calc(var(--pp-original-padding) + var(--pp-overlay))!important; scroll-padding-bottom:var(--pp-overlay); }
  `;
  document.head.appendChild(style);
  let homeStyle;
  let scheduled = false;
  const filterGeometry = new WeakMap();
  // Weeko G2ShapeDrawable's paired cubic corners, top-only for the web sheet.
  // Recompute on actual geometry changes through the existing event scheduler.
  const shapeFilter = element => {
    const w = element.offsetWidth, h = element.offsetHeight;
    if (!w || !h) return;
    const r = Math.min(32 * (parseFloat(root.style.getPropertyValue('--pp-unit')) || 1), w / 2, h);
    const geometry = `${w},${h},${r}`;
    if (filterGeometry.get(element) === geometry) return;
    const path = [`M ${r} 0`, `L ${w-r} 0`];
    const corner = (x0,y0,vx0,vy0,x1,y1,vx1,vy1) => {
      const mx=(x0+x1)/2+(vx0-vx1)*.32, my=(y0+y1)/2+(vy0-vy1)*.32;
      path.push(`C ${x0+vx0*.28} ${y0+vy0*.28} ${x0+vx0*.64} ${y0+vy0*.64} ${mx} ${my}`,
        `C ${x1-vx1*.64} ${y1-vy1*.64} ${x1-vx1*.28} ${y1-vy1*.28} ${x1} ${y1}`);
    };
    corner(w-r,0,r,0,w,r,0,r);
    path.push(`L ${w} ${h}`, `L 0 ${h}`, `L 0 ${r}`);
    corner(0,r,0,-r,r,0,r,0);
    path.push('Z');
    element.style.clipPath = `path('${path.join(' ')}')`;
    filterGeometry.set(element, geometry);
  };
  const shellHeaders = '#app > .header.is-browser,#app > .head,#app > .bili-header,#app > .bili-header-wrapper > .bili-header,.result .bili-header';
  const shellSpacers = '.header-placeholder,.header-spacer,.bili-header-placeholder';
  const shellBack = '.icon-back,.bili-icon-back,.header-back,.header-action-back-btn';
  const shellControls = 'a,button,input,select,textarea,i,svg,[contenteditable],[role="button"],[role="search"],[role^="tab"],[tabindex],[aria-controls],[aria-label],.search,.filter,.tabs,.tab,.icon,.bili-icon,[class*="search-"],[class*="filter-"],[class*="tab-"],[class*="sort-"],[class*="icon-"],[class*="header-action"]';
  const candidates = `.bottom-main,.bili-bottom,.bil-cart-footer.bottom-fixed,.bottom,.popup-container-wrapper,.scroll-container,.scroll-view-content,.category-part-container,a.item,.footer-menu,.footer-menu-wrapper,.footer-tab,.bili-modal,.franky-popup_box,#app > .header,.home-main,.home-search-bar,.search-result-wrap,.filter-wrap,.detail-container-wrap,.product-info-area,.bottom-bar-module,.bil-cart,#cartFooter,.main-goods-container,${shellHeaders},${shellSpacers}`;
  const mark = (element, attribute) => {
    if (!element.hasAttribute(attribute)) element.setAttribute(attribute, '');
  };
  const pad = element => {
    if (!element || element.hasAttribute('data-pp-scroll')) return;
    element.style.setProperty('--pp-original-padding', getComputedStyle(element).paddingBottom);
    mark(element, 'data-pp-scroll');
  };
  const raise = element => {
    if (element.hasAttribute('data-pp-raised')) return;
    const computed = getComputedStyle(element);
    if (computed.position !== 'fixed' && computed.position !== 'sticky') return;
    element.style.setProperty('--pp-original-bottom', computed.bottom === 'auto' ? '0px' : computed.bottom);
    mark(element, 'data-pp-raised');
  };
  const promotionLink = element => element.matches('a.item') && element.protocol === 'https:' &&
    ['www.biligo.com', 'mall.bilibili.com'].includes(element.hostname) &&
    element.pathname === '/neul/index.html' &&
    ['mall_tryoutmissevanlist', 'mall_tryoutmangalist'].includes(pageParameter(new URLSearchParams(element.search)));
  const promotionRow = element => {
    if (!element?.matches('.container')) return;
    const onlyPromotions = element.children.length > 0 && [...element.children].every(promotionLink) &&
      [...element.childNodes].every(node => node.nodeType !== Node.TEXT_NODE || !node.textContent.trim());
    if (onlyPromotions) mark(element, 'data-pp-promotion-row');
    else element.removeAttribute('data-pp-promotion-row');
  };
  const inspect = element => {
    if (appRoot && !appRoot.contains(element) && element.matches(candidates)) {
      observer.observe(element, {
        attributes:true, attributeFilter:element.tagName === 'A' ? ['href', 'class'] : ['class'],
      });
    }
    if (element.matches('.search-result-wrap,.filter-wrap,.detail-container-wrap,.product-info-area,.bottom-bar-module,.bil-cart,#cartFooter,.main-goods-container,.scroll-view-content')) schedule();
    if (isMall && ['/', '/index.html'].includes(location.pathname)) {
      if (element.matches('#app > .header')) {
        if (element.children.length === 1 && element.firstElementChild.matches('.content') &&
            element.textContent.trim() === '会员购' && !element.querySelector('a,button,input,i,[role="button"]')) mark(element, 'data-pp-home-title');
        else element.removeAttribute('data-pp-home-title');
      }
      if (element.matches('.home-main,.home-search-bar')) schedule();
    }
    if (element.matches('.footer-tab') &&
        ['.bili-icon-home', '.bili-icon-movie', '.bili-icon-collection', '.bili-icon-order'].every(selector => element.querySelector(`.bili-nav-bar > .bili-nav-item ${selector}`))) {
      mark(element, 'data-pp-nav');
      const parent = element.parentElement;
      if (parent.matches('.bottom') && parent.children.length === 1 &&
          [...parent.childNodes].every(node => node.nodeType !== Node.TEXT_NODE || !node.textContent.trim())) mark(parent, 'data-pp-nav-spacer');
    }
    if (!isMall || isMallTicketDetail()) {
      if (element.matches('.footer-container > .footer-menu') && element.querySelector('.action-container')) raise(element);
      if (element.matches('.footer-container > .footer-menu-wrapper') && element.querySelector('.footer-menu .action-container')) raise(element);
      if (element.matches('.bili-modal') && element.querySelector('.bili-modal-box') && getComputedStyle(element).position === 'fixed') mark(element, 'data-pp-ticket-modal');
      if (element.matches('.scroll-container')) pad(element.firstElementChild);
      return;
    }
    if (location.pathname === '/neul-next/index.html' && element.matches('.franky-popup_box.is-bottom') && element.querySelector('.filter-board .bottom-btn-group')) {
      raise(element);
      mark(element, 'data-pp-search-filter');
      schedule();
    }
    if (element.matches('.franky-popup_box.is-bottom') && element.querySelector('.sku-container')) {
      raise(element);
      mark(element, 'data-pp-sku-popup');
    }
    if (element.tagName === 'A' && (element.matches('a.item') || element.hasAttribute('data-pp-promotion'))) {
      if (promotionLink(element)) mark(element, 'data-pp-promotion');
      else element.removeAttribute('data-pp-promotion');
      promotionRow(element.parentElement);
    }
    if (element.matches('.bottom-main,.bili-bottom') &&
        ['.icon-index', '.icon-category', '.icon-cart', '.icon-order'].every(selector => element.querySelector(selector))) {
      mark(element, 'data-pp-nav');
      const spacer = element.parentElement.querySelector('.bottom-empty');
      if (spacer) mark(spacer, 'data-pp-nav-spacer');
    } else if (element.matches('.bil-cart-footer.bottom-fixed') ||
        (['/detail.html', '/neul-next/detailuniversal/detail.html'].includes(location.pathname) && element.matches('.bottom') && element.querySelector('.bottom-buy,.bottom-add,.bottom-buy-button,.buy-cart-button'))) {
      raise(element);
    } else if (element.matches('.popup-container-wrapper') && element.querySelector('.sku-container')) {
      raise(element);
    }
    if (element.matches('.scroll-container')) pad(element.firstElementChild);
    if (element.matches('.scroll-view-content')) pad(element);
    if (element.matches('.category-part-container')) pad(element);
  };
  const inspectTree = node => {
    if (!(node instanceof Element)) return;
    if (node.matches(candidates)) inspect(node);
    node.querySelectorAll(candidates).forEach(inspect);
    const parent = node.closest('.popup-container-wrapper,.bottom-main,.bili-bottom,.bottom,.footer-menu,.footer-menu-wrapper,.footer-tab,.bili-modal,.franky-popup_box,#app > .header');
    if (parent) inspect(parent);
    const row = node.closest('[data-pp-promotion-row]');
    if (row) promotionRow(row);
  };
  let geometryFrame = false;
  const applyGeometry = () => {
    geometryFrame = false;
    const scale = config.width > 0 ? window.innerWidth / config.width : 0;
    const overlay = `${Math.max(0, config.bottom) * scale}px`;
    const unit = `${scale || 1}px`;
    if (root.style.getPropertyValue('--pp-overlay') !== overlay) root.style.setProperty('--pp-overlay', overlay);
    if (root.style.getPropertyValue('--pp-unit') !== unit) root.style.setProperty('--pp-unit', unit);
  };
  const scheduleGeometry = () => {
    if (geometryFrame) return;
    geometryFrame = true;
    requestAnimationFrame(applyGeometry);
  };
  const detectLanding = () => {
    if (!genericLanding()) return null;
    if (document.querySelector('.result .tab-title-flex .tab-tilte_creat')) return 'aftersale';
    for (const header of document.querySelectorAll(shellHeaders)) {
      if (!header.querySelector(shellBack)) continue;
      const title = header.querySelector('.header-title,.bili-title-container .title,.header-content .content,.title') ?? header;
      switch (title.textContent.trim()) {
        case '订单中心': return receiving() ? 'receiving' : 'ticket-order';
        case '待收货': return 'receiving';
        case '订单详情': return 'order-detail';
        case '地址管理': return 'address';
        case '电子票': return 'ticket-web';
      }
    }
    return null;
  };
  const syncShellHeaders = page => {
    const shell = shellFamily() === page && (!genericLanding() || landingFamily === page) ? config.shell : null;
    const spacers = new Set();
    for (const header of document.querySelectorAll(`${shellHeaders},[data-pp-shell-header]`)) {
      if (header.matches(shellHeaders)) {
        observer.observe(header, {characterData:true, subtree:true, attributes:true, attributeFilter:['class','href']});
      }
      const back = header.querySelector(shellBack);
      const text = header.textContent.trim();
      const duplicate = !!shell?.title && header.matches(shellHeaders) && back &&
        (text === shell.title || (page === 'receiving' && text === '订单中心')) &&
        !header.matches(shellControls) &&
        ![...header.querySelectorAll(shellControls)].some(control => !back.contains(control)) &&
        !header.querySelector('img,canvas,video,iframe');
      header.toggleAttribute('data-pp-shell-header', !!duplicate);
      if (!duplicate) continue;
      for (const spacer of [header.previousElementSibling, header.nextElementSibling]) {
        if (spacer?.matches(shellSpacers) && !spacer.firstElementChild && !spacer.textContent.trim()) {
          spacers.add(spacer);
          mark(spacer, 'data-pp-shell-spacer');
        }
      }
    }
    for (const spacer of document.querySelectorAll('[data-pp-shell-spacer]')) {
      if (!spacers.has(spacer)) spacer.removeAttribute('data-pp-shell-spacer');
    }
  };
  let wasRecognized = false;
  const apply = () => {
    flushInspection();
    scheduled = false;
    landingFamily = detectLanding();
    const landing = genericLanding() ? `${location.href}\n${landingFamily ?? ''}` : null;
    if (bridgeToken && landing && landing !== reportedLanding && window.flutter_inappwebview?.callHandler) {
      reportedLanding = landing;
      window.flutter_inappwebview.callHandler('piliMallPageFamily', bridgeToken, location.href, landingFamily ?? '');
    }
    if (!landing) reportedLanding = null;
    const identified = recognized();
    if (identified && !wasRecognized) {
      inspectTree(document.body);
      pad(document.body);
    }
    wasRecognized = identified;
    if (!identified) {
      syncShellHeaders(null);
      root.removeAttribute('data-pp-mall');
      root.removeAttribute('data-pp-page');
      root.removeAttribute('data-pp-dark');
      root.removeAttribute('data-pp-ticket-highlight');
      return;
    }
    root.setAttribute('data-pp-mall', '');
    // Android logical pixels and CSS pixels differ when a page has its own
    // viewport width. Do not use screen density as the conversion factor.
    applyGeometry();
    const home = isMall && ['/', '/index.html'].includes(location.pathname) &&
      document.querySelector('#app > .franky-scroll-view .head-container > .home-search-bar .bili-search-wrap') &&
      document.querySelector('#app > .franky-scroll-view .home-main');
    const params = query();
    let page = home ? 'home' : null;
    const ticketActivity =
      (isMall && location.pathname === '/neul-next/ticket/home.html') ||
      (!isMall && ['/platform/home.html', '/platform/search.html', '/m/platform/home.html', '/m/platform/search.html'].includes(location.pathname));
    if (ticketActivity) page = 'ticket-activity';
    const ticketDetail = isMall ? isMallTicketDetail() :
      !!params.get('id') && ['/platform/detail.html', '/m/platform/detail.html', '/h5/detail.html'].includes(location.pathname);
    if (ticketDetail) page = 'ticket-detail';
    if (isMall && location.pathname === '/neul-next/ticket/movieHome.html') page = 'ticket-movie';
    if (isMall && location.pathname === '/neul-next/ticket/collection.html') page = 'ticket-collection';
    if (isMall && location.pathname === '/orderlist.html') page = receiving() ? 'receiving' : 'ticket-order';
    if (isElectronicTicket()) page = 'ticket-web';
    if (isMall && location.pathname === '/orderdetail.html') page = 'order-detail';
    if (isMall && location.pathname === '/couponlist.html') page = 'coupon';
    if (isMall && routerPaths.has(location.pathname)) {
      const accountPage = pageParameter(params);
      if (accountPage === 'box_me') page = 'account';
      if (aftersalePages.has(accountPage)) page = 'aftersale';
      if (!genericLanding() && shellFamily()) page = shellFamily();
    }
    if (isMall && location.pathname === '/addresslist.html') page = 'address';
    if (landingFamily) page = landingFamily;
    syncShellHeaders(page);
    if (isMall && location.pathname === '/category.html' && document.querySelector('.category-main .category-part-container') && document.querySelector('.header .search-input')) page = 'category';
    if (isMall && routerPaths.has(location.pathname) && pageParameter(params) === 'flow_searchresult' && document.querySelector('.search-result-wrap .header-sticky .header-wrap') && document.querySelector('.search-result-wrap .filter-wrap')) page = 'search';
    if (isMall && ['/list.html', '/newlist.html'].includes(location.pathname) && document.querySelector('#app .main-goods-container') && document.querySelector('#app .main-filter-bar')) page = 'list';
    if (isMall && ['/detail.html', '/neul-next/detailuniversal/detail.html'].includes(location.pathname) && document.querySelector('.detail-container-wrap .product-info-area') && document.querySelector('.detail-container-wrap .bottom-bar-module .buy-cart-button')) page = 'detail';
    if (isMall && routerPaths.has(location.pathname) && pageParameter(params) === 'mall_cart' && document.querySelector('.bil-cart #cartHeader') && document.querySelector('.bil-cart #cartFooter .footer-content')) page = 'cart';
    const themed = page && homeStyle && config.theme;
    if (themed) root.setAttribute('data-pp-page', page);
    else root.removeAttribute('data-pp-page');
    root.toggleAttribute('data-pp-dark', !!themed && page !== 'ticket-web' && config.theme['color-scheme'] === 'dark');
    root.toggleAttribute('data-pp-ticket-highlight',
      ['ticket-web', 'ticket-order', 'order-detail'].includes(page) &&
      config.ticketHighlight === location.href.split('#', 1)[0]);
    if (page === 'search') {
      const height = `${document.querySelector('.search-result-wrap .header-sticky').getBoundingClientRect().height}px`;
      if (root.style.getPropertyValue('--pp-search-header-height') !== height) root.style.setProperty('--pp-search-header-height', height);
      document.querySelectorAll('[data-pp-search-filter] .filter-board').forEach(shapeFilter);
    }
    root.toggleAttribute('data-pp-inner-scroll', !!document.querySelector('.search-result-wrap .scroll-view-content,.bil-cart .shop-item .scroll-view-content'));
  };
  const schedule = () => {
    if (!scheduled) {
      scheduled = true;
      requestAnimationFrame(apply);
    }
  };
  const scan = () => {
    if (!recognized()) { schedule(); return; }
    inspectTree(document.body);
    pad(document.body);
    wasRecognized = true;
    schedule();
  };
  const additions = new Set(), changed = new Set();
  const appRoot = document.getElementById('app');
  const structuralParents = `.popup-container-wrapper,.bottom-main,.bili-bottom,.bottom,.footer-menu,.footer-menu-wrapper,.footer-tab,.bili-modal,.franky-popup_box,#app > .header,${shellHeaders},${shellSpacers}`;
  const flushInspection = () => {
    for (const node of additions) if (node.isConnected && !additions.has(node.parentElement)) inspectTree(node);
    for (const node of changed) {
      if (!node.isConnected || additions.has(node)) continue;
      inspect(node);
      promotionRow(node);
    }
    additions.clear();
    changed.clear();
  };
  const observer = new MutationObserver(records => {
    if (!recognized()) {
      if (genericLanding()) schedule();
      return;
    }
    for (const record of records) {
      const target = record.target;
      if (record.type === 'characterData') {
        const header = target.parentElement?.closest(shellHeaders);
        if (header) changed.add(header);
      } else if (record.type === 'childList') {
        for (const node of record.addedNodes) {
          if (node instanceof Element && (node.matches(candidates) ||
              node.querySelector(candidates))) additions.add(node);
        }
        if (target instanceof Element) {
          if (genericLanding() && target.closest('.result,.tab-title-flex')) schedule();
          if (target.matches(`${candidates},.container`)) changed.add(target);
          const parent = target.closest(structuralParents);
          if (parent) changed.add(parent);
        }
      }
      else if (target instanceof Element) {
        if (target.matches(candidates) || target.hasAttribute('data-pp-promotion')) changed.add(target);
        const header = target.closest(shellHeaders);
        if (header) changed.add(header);
      }
    }
    if (additions.size || changed.size) schedule();
  });
  observer.observe(document.body, appRoot
    ? {childList:true, subtree:true}
    : {childList:true, subtree:true, attributes:true, attributeFilter:['class','href']});
  if (appRoot && appRoot !== document.body) {
    observer.observe(appRoot, {subtree:true, attributes:true, attributeFilter:['class','href']});
  }
  const historyChanged = () => { resetScroll(); landingFamily = reportedLanding = null; scan(); };
  for (const name of ['pushState', 'replaceState']) {
    const original = history[name];
    history[name] = function(...args) {
      const result = Reflect.apply(original, this, args);
      historyChanged();
      return result;
    };
  }
  window.addEventListener('popstate', historyChanged);
  window.addEventListener('flutterInAppWebViewPlatformReady', schedule, {once:true});
  window.addEventListener('resize', schedule);
  window.visualViewport?.addEventListener('resize', schedule);
  const scrollPositions = new WeakMap();
  const overlaySelector = '.bili-modal,.franky-popup_box,.popup-container-wrapper,.pswp--open,.search-board';
  const scrollSelector = '.scroll-view-container,.scroll-view-content,.scroll-container,.franky-scroll-view,.category-part-container';
  let gesture, scrollTimer, scrollFrame, scrollDelta = 0, scrollTop = false, reported = false;
  const reportScroll = ended => {
    if (bridgeToken && config.scrollEnabled && !document.hidden && window.flutter_inappwebview?.callHandler) {
      window.flutter_inappwebview.callHandler('piliMallScroll', bridgeToken, location.href, {
        delta: config.width > 0 ? scrollDelta * config.width / window.innerWidth : 0,
        ended, top: scrollTop,
      });
    }
    scrollDelta = 0;
  };
  const resetScroll = () => {
    clearTimeout(scrollTimer);
    cancelAnimationFrame(scrollFrame);
    scrollFrame = null;
    scrollDelta = 0;
    scrollTop = false;
    reported = false;
    gesture = null;
  };
  const flushScroll = () => {
    if (!scrollDelta) return;
    reported = true;
    reportScroll(false);
  };
  const endScroll = () => {
    flushScroll();
    if (reported) reportScroll(true);
    resetScroll();
  };
  document.addEventListener('pointerdown', event => {
    if (!event.isPrimary) return;
    endScroll();
    if (!config.scrollEnabled || document.hidden || !root.hasAttribute('data-pp-page') ||
        !(event.target instanceof Element) || event.target.closest(overlaySelector)) return;
    for (let node = event.target; node; node = node.parentElement) {
      if (node === document.scrollingElement || node.matches(scrollSelector)) {
        scrollPositions.set(node, node.scrollTop);
      }
    }
    gesture = {id: event.pointerId, target: event.target, x: event.clientX, y: event.clientY, direction: 0, element: null};
  }, {passive:true});
  document.addEventListener('pointermove', event => {
    if (!gesture || !event.isPrimary || event.pointerId !== gesture.id) return;
    const dy = gesture.y - event.clientY;
    const dx = gesture.x - event.clientX;
    if (Math.abs(dy) > Math.abs(dx)) {
      gesture.direction = Math.sign(dy);
      gesture.x = event.clientX;
      gesture.y = event.clientY;
    }
  }, {passive:true});
  // Fallback for WebViews without a reliable scrollend, after touch release.
  const scheduleScrollEnd = () => {
    clearTimeout(scrollTimer);
    scrollTimer = setTimeout(endScroll, 140);
  };
  const releaseGesture = (event, nativeScroll) => {
    if (!gesture || !event.isPrimary || event.pointerId !== gesture.id) return;
    gesture.nativeScroll = nativeScroll;
    gesture.released = !nativeScroll;
    scheduleScrollEnd();
  };
  document.addEventListener('pointerup', event => releaseGesture(event, false), {passive:true});
  // Native touch scrolling can take over without lifting the finger. When it
  // does, the same scroller can reverse even though pointermove has stopped.
  document.addEventListener('pointercancel', event => releaseGesture(event, true), {passive:true});
  document.addEventListener('visibilitychange', resetScroll);
  document.addEventListener('scroll', event => {
    if (!recognized()) return;
    const element = event.target === document ? document.scrollingElement : event.target;
    if (!(element instanceof Element) ||
        element.closest(overlaySelector) ||
        (element !== document.scrollingElement &&
          !element.matches(scrollSelector))) return;
    const position = element.scrollTop;
    const previous = scrollPositions.get(element) ?? position;
    scrollPositions.set(element, position);
    const delta = position - previous;
    if (!delta || !gesture || !config.scrollEnabled || document.hidden || !root.hasAttribute('data-pp-page') ||
        (Math.sign(delta) !== gesture.direction &&
          !(gesture.nativeScroll && (!gesture.direction || gesture.element === element))) ||
        !element.contains(gesture.target) ||
        (gesture.element && gesture.element !== element)) return;
    gesture.element = element;
    if (gesture.nativeScroll) gesture.direction = Math.sign(delta);
    if (scrollDelta && Math.sign(scrollDelta) !== Math.sign(delta)) flushScroll();
    scrollDelta += delta;
    scrollTop = position <= 0;
    scrollFrame ??= requestAnimationFrame(() => {
      scrollFrame = null;
      flushScroll();
    });
    if (gesture.released || gesture.nativeScroll) scheduleScrollEnd();
  }, {capture:true, passive:true});
  document.addEventListener('scrollend', event => {
    if (gesture?.element &&
        (event.target === gesture.element || event.target === document)) endScroll();
  }, {capture:true, passive:true});
  let accountClick;
  if (isMall) document.addEventListener('click', event => {
    accountClick = null;
    if (!isAccount() || !(event.target instanceof Element)) return;
    const ticket = event.target.closest('.me-page .func-list > .func-item');
    const order = event.target.closest('.me-page .entry-list > .entry-item');
    if (ticket?.querySelector('.text')?.textContent.trim() === '电子票') {
      accountClick = {kind: 'ticket', at: performance.now()};
    } else if (order?.querySelector('.text')?.textContent.trim() === '待收货') {
      accountClick = {kind: 'receiving', at: performance.now()};
    }
  }, true);
  async function trimStaticCache(maxBytes) {
    if (!isMall || !window.caches || navigator.onLine !== true ||
        document.visibilityState !== 'visible') return;
    const estimate = async () => {
      const storage = await navigator.storage?.estimate();
      return storage?.usageDetails?.caches;
    };
    let usage = await estimate();
    if (usage != null && usage <= maxBytes) return usage;
    const used = new Set(performance.getEntriesByType('resource').map(entry => entry.name));
    const entries = [];
    let total = 0;
    for (const name of await caches.keys()) {
      if (!/^\d{14}neul$/.test(name)) continue;
      const cache = await caches.open(name);
      for (const request of await cache.keys()) {
        const url = new URL(request.url);
        if (request.method !== 'GET' || url.origin !== 'https://s1.hdslb.com' ||
            url.search || !/^\/bfs\/static\/neul(?:-next)?\/.+\.(?:js|css|woff2?)$/i.test(url.pathname)) continue;
        let bytes = 0;
        if (usage == null) {
          const response = await cache.match(request);
          if (!response?.ok) continue;
          bytes = Number(response.headers.get('content-length'));
          if (!Number.isSafeInteger(bytes) || bytes <= 0) continue;
          total += bytes;
        }
        if (!used.has(request.url)) entries.push({cache, request, bytes});
      }
    }
    let removed = 0;
    for (const entry of entries) {
      if ((usage ?? total) <= maxBytes || removed >= 64 ||
          navigator.onLine !== true || document.visibilityState !== 'visible') break;
      if (performance.getEntriesByName(entry.request.url, 'resource').length) continue;
      if (await entry.cache.delete(entry.request)) {
        total -= entry.bytes;
        removed++;
        if (usage != null && removed % 8 === 0) usage = await estimate() ?? usage;
      }
    }
    return usage == null ? total : (await estimate() ?? usage);
  }
  window.__piliMallAdapter = {
    trimStaticCache,
    updateGeometry(width, bottom) {
      config.width = width;
      config.bottom = bottom;
      scheduleGeometry();
    },
    accountAppShortcut(url) {
      if (!isAccount() || !url.startsWith('bilibili://mall/')) return null;
      // The page can decorate the configured URL before opening it. Use the
      // recent click on its actual shortcut if a new window did not carry it.
      if (accountClick && performance.now() - accountClick.at < 2000) {
        return accountClick.kind;
      }
      // Match the click against the shortcuts configured by the official page.
      let config;
      try {
        config = JSON.parse(localStorage.getItem('centerConfig'));
      } catch (error) {
        if (error instanceof SyntaxError) return null;
        throw error;
      }
      const functions = config?.funcList?.data;
      const orders = config?.orderList?.data;
      if (Array.isArray(functions) && functions.some(entry => entry?.name === '电子票' && entry.jumpUrl === url)) return 'ticket';
      if (Array.isArray(orders) && orders.some(entry => entry?.name === '待收货' && entry.jumpUrl === url)) return 'receiving';
      return null;
    },
    update(next) {
      const widthChanged = next.width !== undefined && config.width !== next.width;
      const shellChanged = next.shell !== undefined;
      if (next.scrollEnabled === false) resetScroll();
      config = {...config, ...next};
      if (shellChanged && genericLanding() && shellMatches() && !config.shell.family) {
        reportedLanding = null;
      }
      const styleSource = window.__piliMallStyle ?? next.homeStyle;
      let styleChanged = false;
      if (styleSource && !homeStyle) {
        homeStyle = document.createElement('style');
        homeStyle.id = 'piliplus-mall-home';
        homeStyle.textContent = styleSource;
        document.head.appendChild(homeStyle);
        styleChanged = true;
      }
      for (const [name, value] of Object.entries(next.theme ?? {})) {
        if (root.style.getPropertyValue(`--pp-${name}`) !== String(value)) {
          root.style.setProperty(`--pp-${name}`, String(value));
          styleChanged = true;
        }
      }
      if (shellChanged && recognized()) scan();
      else if (styleChanged || widthChanged || shellChanged) schedule();
      else scheduleGeometry();
    },
    dismissOverlay() {
      if (!recognized()) return false;
      const selectors = isMall && !location.pathname.startsWith('/neul-next/ticket') ? '.popup-container-wrapper .popup-close,.franky-popup_box > .popup-container > .popup-close,.search-board .cancel,.franky-popup_box .filter-board .filter-close,.pswp--open .pswp__button--close' : '.bili-modal .bili-modal-close,.bili-modal .bili-icon-fold,.pswp--open .pswp__button--close';
      const buttons = [...document.querySelectorAll(selectors)].reverse();
      for (const button of buttons) {
        const panel = button.closest('.popup-container-wrapper,.search-board,.bili-modal,.pswp--open,.franky-popup_box');
        const rect = button.getBoundingClientRect();
        if (getComputedStyle(panel).display !== 'none' && getComputedStyle(panel).visibility !== 'hidden' && rect.width > 0 && rect.height > 0) {
          button.click();
          return true;
        }
      }
      return false;
    },
  };
  if (window.__piliMallConfig) window.__piliMallAdapter.update(window.__piliMallConfig);
  else if (window.__piliMallStyle) window.__piliMallAdapter.update({});
  scan();
})();
