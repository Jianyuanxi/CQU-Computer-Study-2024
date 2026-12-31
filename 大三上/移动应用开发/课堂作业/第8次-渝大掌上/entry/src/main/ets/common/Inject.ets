/**
 * 注入到统一身份认证登录页（sso.cqu.edu.cn）的脚本。
 * 登录页是 Angular 单页应用：账号框 #nameInput，密码框 input[type=password]，登录按钮 #submitBtn；
 * 表单在页面加载后才渲染，所以脚本都轮询等待元素出现（最多 10 秒）。
 */
export class Inject {
  /** 监听登录动作：点登录按钮或按回车时，把账号密码通过 cquBridge 交给原生侧 */
  static readonly HOOK_LOGIN: string = `
(function () {
  if (window.__cquHooked) { return 'hooked'; }
  window.__cquHooked = true;
  function send() {
    var u = document.querySelector('#nameInput');
    var p = document.querySelector('input[type=password]');
    if (u && p && u.value && p.value && window.cquBridge) {
      window.cquBridge.onLogin(u.value, p.value);
    }
  }
  document.addEventListener('click', function (e) {
    if (e.target && e.target.closest && e.target.closest('#submitBtn')) { send(); }
  }, true);
  document.addEventListener('keydown', function (e) {
    if (e.key === 'Enter') { send(); }
  }, true);
  return 'ok';
})();`;

  /** 生成自动填写脚本。账号密码用 JSON.stringify 转义后再拼进脚本，防止引号注入 */
  static fill(username: string, password: string): string {
    return `
(function (u, p) {
  function setVal(el, v) {
    var setter = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set;
    setter.call(el, v);
    el.dispatchEvent(new Event('input', { bubbles: true }));
    el.dispatchEvent(new Event('change', { bubbles: true }));
  }
  var n = 0;
  var t = setInterval(function () {
    var a = document.querySelector('#nameInput');
    var b = document.querySelector('input[type=password]');
    if (a && b) { clearInterval(t); setVal(a, u); setVal(b, p); }
    if (++n > 40) { clearInterval(t); }
  }, 250);
  return 'ok';
})(${JSON.stringify(username)}, ${JSON.stringify(password)});`;
  }

  /**
   * 手机适配样式：页面底部留出悬浮页签栏的位置，智能助手机器人上移避开页签栏，
   * 去掉点按时的灰色高亮。教务站点整页滚动（没有内部滚动容器），给 body 加内边距即可。
   */
  static mobileCss(bottomPad: number): string {
    return `
(function () {
  var id = '__cqu_mobile_css';
  var s = document.getElementById(id);
  if (!s) { s = document.createElement('style'); s.id = id; (document.head || document.documentElement).appendChild(s); }
  // 只有登录页（整屏设计）不留白；教务页即使一屏放得下也要留白，否则页脚会压在页签栏底下
  var pad = location.host.indexOf('sso.') !== 0;
  // 留白区填页面底部的颜色，避免出现一截颜色不同的底边
  // 取左边缘而不是正中：正中常落在白色卡片上，左边缘才是页面底色
  var e = document.elementFromPoint(3, innerHeight - 4), fill = 'rgb(255, 255, 255)';
  while (e) {
    var c = getComputedStyle(e).backgroundColor;
    if (c && c !== 'rgba(0, 0, 0, 0)' && c !== 'transparent') { fill = c; break; }
    e = e.parentElement;
  }
  // body 本身是白底，会盖住追加的留白，所以 html 和 body 一起染
  s.textContent = 'html,body{background:' + fill + ' !important;}' +
    // 教务站 body 固定 100% 高且 border-box，单加内边距不会变长；改成自适应高度，留白才真正追加在页脚下面
    'body{' + (pad ? 'height:auto !important;min-height:100% !important;padding-bottom:${bottomPad}px !important;' : '') + '-webkit-tap-highlight-color:transparent;}' +
    '.ai-icon{bottom:${bottomPad + 64}px !important;transform:scale(0.85);transform-origin:right bottom;}' +
    // 顶栏搜索按钮：形状和旁边的设置按钮一致（30x28 圆角胶囊），用校徽金色突出
    '.header-feature-finder{width:30px !important;height:28px !important;min-width:0 !important;padding:0 !important;border-radius:14px !important;' +
    'background:#F6C452 !important;border-color:#F6C452 !important;box-shadow:0 2px 8px rgba(246,196,82,.45) !important;' +
    'display:flex !important;align-items:center;justify-content:center;}' +
    '.header-feature-finder .finder-trigger{width:30px !important;height:28px !important;min-width:0 !important;padding:0 !important;border:0 !important;' +
    'display:flex !important;align-items:center;justify-content:center;}' +
    '.header-feature-finder .finder-trigger *{color:#003A7A !important;fill:#003A7A !important;}' +
    // 考试卡片：桌面布局一行排不下监考老师和座位、考场，窄屏改为换行，标签「葛亮 [主]」不拆开
    '.list-item .tag-wrap,.list-item .exam-other-detail{flex-wrap:wrap !important;row-gap:4px;min-width:0;}' +
    '.list-item .tag-wrap>*,.list-item .exam-other-detail>*{min-width:0;max-width:100%;overflow-wrap:anywhere;}' +
    '.list-item .chief-tag,.list-item .assistant-tag{white-space:nowrap !important;}' +
    // 卡片原本固定 180px 高，换行后内容会被截掉，改为自适应；人员图标挪到左侧固定位置，换到第二行的标签与第一行对齐
    '.list-item{height:auto !important;min-height:180px;}' +
    '.list-item .tag-wrap{position:relative;padding-left:24px !important;}' +
    '.list-item .tag-wrap>i.anticon{position:absolute;left:0;top:5px;}';
  return 'ok';
})();`;
  }

  /**
   * 取网页最顶部的背景色，给状态栏区域染同色；
   * 顶部是图片（如登录页的校园横幅）时返回 image，外壳让网页直接铺到状态栏下面。
   */
  static readonly TOP_COLOR: string = `
(function () {
  var e = document.elementFromPoint(innerWidth / 2, 2);
  while (e) {
    var st = getComputedStyle(e), c = st.backgroundColor;
    if (c && c !== 'rgba(0, 0, 0, 0)' && c !== 'transparent') { return c; }
    if (e.tagName === 'IMG' || e.tagName === 'CANVAS' || e.tagName === 'VIDEO' || st.backgroundImage.indexOf('url(') >= 0) { return 'image'; }
    e = e.parentElement;
  }
  return 'rgb(255, 255, 255)';
})();`;

  /** 按文字点击教务首页「我的服务」里的入口；找不到返回 none */
  static clickService(name: string): string {
    return `
(function (n) {
  var all = document.querySelectorAll('.service-card-item *, .list-item *');
  for (var i = 0; i < all.length; i++) {
    var el = all[i];
    if (el.children.length === 0 && (el.innerText || '').trim() === n) {
      (el.closest('.list-item') || el).click();
      return 'ok';
    }
  }
  return 'none';
})(${JSON.stringify(name)});`;
  }

  /** 登录页铺到状态栏下后，把左上角悬浮的「查看公告」按钮往下挪，避开状态栏 */
  static noticeDown(px: number): string {
    return `
(function () {
  var n = 0;
  var t = setInterval(function () {
    var host = document.querySelector('app-floatting-notice-button');
    var els = host ? host.querySelectorAll('*') : [];
    for (var i = 0; i < els.length; i++) {
      var p = getComputedStyle(els[i]).position;
      if (p === 'fixed' || p === 'absolute') {
        if (!els[i].dataset.cquMoved) {
          els[i].dataset.cquMoved = '1';
          els[i].style.marginTop = '${px}px';
        }
        clearInterval(t);
        return;
      }
    }
    if (++n > 40) { clearInterval(t); }
  }, 250);
  return 'ok';
})();`;
  }

  /** 一键登录：点登录按钮 */
  static readonly SUBMIT: string = `
(function () {
  var b = document.querySelector('#submitBtn');
  if (!b) { return 'none'; }
  b.click();
  return 'ok';
})();`;
}
