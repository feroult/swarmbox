import 'dart:convert';

/// What the app's one WebView draws: a Mermaid diagram, or a web page of the box.
enum WebRenderKind { mermaid, html }

/// The theme's colours a page is drawn in, as CSS colours (`#rrggbb`).
typedef WebRenderTheme = ({
  bool dark,
  String background,
  String surface,
  String text,
  String muted,
  String accent,
  String line,
});

/// The policy of every page: nothing is fetched (no network, no box, no file), only the page's own inline scripts and
/// styles run, pictures only from `data:` and `blob:`. A sandboxed `srcdoc` frame inherits it, so an `.html` file is
/// held to it too.
const webRenderPolicy =
    "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data: blob:; "
    "font-src data:; media-src data: blob:; frame-src 'self' about: data:; form-action 'none'; base-uri 'none'";

/// The page the WebView loads (by string, never from an address): the host, which draws [source] as [kind] in
/// [theme]. A diagram needs [mermaidJs], the bundled Mermaid; an `.html` file is put in an `<iframe sandbox=
/// "allow-scripts">` (scripts, but no same origin, no forms, no pop-ups, no navigation of the app), its links handed
/// to the app.
///
/// The host talks to the app with JSON, each message stamped with its frame's name (`frame`, the web build's
/// `<iframe name>`): `{"type":"size","width":…,"height":…}` once drawn, `{"type":"error",…}`,
/// `{"type":"image","data":"<base64 PNG>"}` after the app sends `"export"`, `{"type":"link","href":…}`.
String webRenderPage({
  required WebRenderKind kind,
  required String source,
  required WebRenderTheme theme,
  String? mermaidJs,
  bool interactive = false,
}) {
  final doc = kind == WebRenderKind.html ? sandboxedDocument(source) : source;
  final config = jsonEncode({'kind': kind.name, 'source': doc, 'theme': _themeJson(theme), 'zoom': interactive});
  final b = StringBuffer()
    ..write('<!doctype html><html><head><meta charset="utf-8">')
    ..write('<meta http-equiv="Content-Security-Policy" content="$webRenderPolicy">')
    ..write('<meta name="viewport" content="width=device-width, initial-scale=1, minimum-scale=1, maximum-scale=5">')
    ..write('<style>${_css(theme, kind, interactive)}</style></head><body>')
    ..write('<div id="stage"></div>');
  if (kind == WebRenderKind.mermaid && mermaidJs != null) b.write('<script>${_scriptEnd(mermaidJs)}</script>');
  b
    ..write('<script>window.SB_CONFIG=${config.replaceAll('</', r'<\/')};</script>')
    ..write('<script>$_hostJs</script></body></html>');
  return b.toString();
}

/// [html], the file, as the sandboxed frame's document: a small script first that hands every link to the app instead
/// of following it (the app opens a web address in the browser view, a file of the box in the viewer).
String sandboxedDocument(String html) => '<script>$_linkJs</script>$html';

Map<String, Object> _themeJson(WebRenderTheme t) => {
  'dark': t.dark,
  'background': t.background,
  'surface': t.surface,
  'text': t.text,
  'muted': t.muted,
  'accent': t.accent,
  'line': t.line,
};

/// Script safe inside a `<script>` element: no `</script` that would close it (only that, since a `</` of a regular
/// expression must stay as it is). JSON goes in with every `</` escaped instead, which only strings hold.
String _scriptEnd(String js) => js.replaceAllMapped(RegExp('</(script)', caseSensitive: false), (m) => '<\\/${m[1]}');

String _css(WebRenderTheme t, WebRenderKind kind, bool interactive) {
  final html = kind == WebRenderKind.html;
  return [
    'html,body{margin:0;padding:0;height:100%;background:${html ? '#ffffff' : t.background};color:${t.text};'
        'font-family:system-ui,-apple-system,Roboto,sans-serif;-webkit-text-size-adjust:100%}',
    '#stage{position:relative;width:100%;height:100%;overflow:hidden;'
        '${interactive && !html ? 'touch-action:none;' : ''}}',
    '#stage iframe{border:0;width:100%;height:100%;display:block;background:#ffffff}',
    '#pan{width:100%;height:100%;transform-origin:0 0}',
    '#pan svg{display:block;width:100%;height:100%}',
    // Mermaid's glow under each shape blurs on a phone's screen and in the shared picture: flat, as the app draws.
    '#pan svg *{filter:none !important}',
    '.err{padding:12px;font:13px/18px ui-monospace,monospace;color:${t.muted};white-space:pre-wrap}',
  ].join();
}

/// Inside the sandboxed frame: a tap on a link goes to the app (through the host), never navigates.
const _linkJs = r'''
document.addEventListener('click',function(e){
  var a=e.target&&e.target.closest?e.target.closest('a[href]'):null;
  if(!a)return;var h=a.getAttribute('href')||'';if(h.charAt(0)==='#')return;
  e.preventDefault();parent.postMessage(JSON.stringify({sbLink:h}),'*');
},true);
''';

/// The host: draws the diagram or frames the page, reports its size, exports the diagram as a PNG on demand, and
/// (when interactive) pinch-zooms and pans the diagram, double tap to zoom in or back.
const _hostJs = r'''
(function(){
var C=window.SB_CONFIG,stage=document.getElementById('stage');
function post(o){o.frame=window.name||'';var s=JSON.stringify(o);
  if(window.SbHost&&window.SbHost.postMessage)window.SbHost.postMessage(s);
  else if(window.parent&&window.parent!==window)window.parent.postMessage(s,'*');}
window.sbReceive=function(m){if(m==='export')exportPng();};
window.addEventListener('message',function(e){
  if(e.source===window.parent&&typeof e.data==='string'){window.sbReceive(e.data);return;}
  var f=stage.querySelector('iframe');
  if(f&&e.source===f.contentWindow&&typeof e.data==='string'){
    try{var d=JSON.parse(e.data);if(d&&typeof d.sbLink==='string')post({type:'link',href:d.sbLink});}catch(_){}
  }
});
function fail(msg){var p=document.createElement('div');p.className='err';p.textContent=msg;stage.appendChild(p);
  post({type:'error',message:msg});}
function size(){var s=stage.querySelector('svg');if(!s)return;var v=s.viewBox&&s.viewBox.baseVal;
  var w=v&&v.width?v.width:s.getBoundingClientRect().width,h=v&&v.height?v.height:s.getBoundingClientRect().height;
  post({type:'size',width:w,height:h});}
function exportPng(){
  var s=stage.querySelector('svg');if(!s){post({type:'error',message:'no diagram'});return;}
  var v=s.viewBox.baseVal,w=Math.ceil(v.width||s.getBoundingClientRect().width),h=Math.ceil(v.height||s.getBoundingClientRect().height);
  var k=Math.max(1,Math.min(3,2400/Math.max(w,h)));
  var c=s.cloneNode(true);c.setAttribute('width',w);c.setAttribute('height',h);c.removeAttribute('style');
  c.setAttribute('xmlns','http://www.w3.org/2000/svg');
  var img=new Image();
  img.onload=function(){
    try{var cv=document.createElement('canvas');var pad=Math.round(16*k);
      cv.width=Math.round(w*k)+2*pad;cv.height=Math.round(h*k)+2*pad;var g=cv.getContext('2d');
      g.fillStyle=C.theme.background;g.fillRect(0,0,cv.width,cv.height);g.drawImage(img,pad,pad,w*k,h*k);
      post({type:'image',data:cv.toDataURL('image/png').split(',')[1]});
    }catch(err){post({type:'error',message:String(err)});}
  };
  img.onerror=function(){post({type:'error',message:'export failed'});};
  img.src='data:image/svg+xml;charset=utf-8,'+encodeURIComponent(new XMLSerializer().serializeToString(c));
}
function zoomable(el){
  var sc=1,tx=0,ty=0,pts={},start=null,lastTap=0;
  function apply(){el.style.transform='translate('+tx+'px,'+ty+'px) scale('+sc+')';}
  function clamp(){sc=Math.max(1,Math.min(6,sc));if(sc===1){tx=0;ty=0;}}
  stage.addEventListener('pointerdown',function(e){pts[e.pointerId]={x:e.clientX,y:e.clientY};start=null;
    var now=Date.now();if(Object.keys(pts).length===1&&now-lastTap<300){
      var r=stage.getBoundingClientRect(),x=e.clientX-r.left,y=e.clientY-r.top;
      if(sc>1){sc=1;}else{var n=2.5;tx=x-(x-tx)*n/sc;ty=y-(y-ty)*n/sc;sc=n;}clamp();apply();lastTap=0;return;}
    lastTap=now;});
  stage.addEventListener('pointermove',function(e){if(!pts[e.pointerId])return;var p=pts[e.pointerId];
    var ids=Object.keys(pts);
    if(ids.length===1){if(sc>1){tx+=e.clientX-p.x;ty+=e.clientY-p.y;apply();}}
    else if(ids.length===2){var o=pts[ids[0]==String(e.pointerId)?ids[1]:ids[0]];
      var d0=Math.hypot(p.x-o.x,p.y-o.y),d1=Math.hypot(e.clientX-o.x,e.clientY-o.y);
      if(d0>0){var r=stage.getBoundingClientRect(),mx=(e.clientX+o.x)/2-r.left,my=(e.clientY+o.y)/2-r.top;
        var n=Math.max(1,Math.min(6,sc*d1/d0));tx=mx-(mx-tx)*n/sc;ty=my-(my-ty)*n/sc;sc=n;clamp();apply();}}
    p.x=e.clientX;p.y=e.clientY;});
  function up(e){delete pts[e.pointerId];}
  stage.addEventListener('pointerup',up);stage.addEventListener('pointercancel',up);
  stage.addEventListener('wheel',function(e){if(!e.ctrlKey)return;e.preventDefault();
    var r=stage.getBoundingClientRect(),x=e.clientX-r.left,y=e.clientY-r.top;
    var n=Math.max(1,Math.min(6,sc*Math.exp(-e.deltaY/200)));tx=x-(x-tx)*n/sc;ty=y-(y-ty)*n/sc;sc=n;clamp();apply();},
    {passive:false});
}
if(C.kind==='html'){
  var f=document.createElement('iframe');f.setAttribute('sandbox','allow-scripts');f.setAttribute('srcdoc',C.source);
  f.setAttribute('title','page');stage.appendChild(f);f.addEventListener('load',function(){post({type:'size',width:0,height:0});});
  return;
}
var M=window.mermaid;if(!M){fail('Mermaid is not loaded');return;}
var t=C.theme;
try{
M.initialize({startOnLoad:false,securityLevel:'strict',suppressErrorRendering:true,theme:'base',htmlLabels:false,
  flowchart:{htmlLabels:false,useMaxWidth:true},fontFamily:'system-ui,-apple-system,Roboto,sans-serif',
  themeVariables:{darkMode:t.dark,background:t.background,primaryColor:t.surface,primaryTextColor:t.text,
    primaryBorderColor:t.accent,secondaryColor:t.surface,tertiaryColor:t.background,lineColor:t.muted,textColor:t.text,
    mainBkg:t.surface,nodeBorder:t.accent,clusterBkg:t.background,clusterBorder:t.line,titleColor:t.text,
    edgeLabelBackground:t.background,noteBkgColor:t.surface,noteTextColor:t.text,noteBorderColor:t.line,
    actorBkg:t.surface,actorBorder:t.accent,actorTextColor:t.text,actorLineColor:t.muted,signalColor:t.text,
    signalTextColor:t.text,labelBoxBkgColor:t.surface,labelBoxBorderColor:t.line,labelTextColor:t.text,
    loopTextColor:t.text,stateBkg:t.surface,stateLabelColor:t.text,compositeBackground:t.background,
    transitionColor:t.muted,transitionLabelColor:t.text,specialStateColor:t.accent,altBackground:t.background,
    fontSize:'15px'}});
M.render('sb-diagram',C.source).then(function(r){
  var pan=document.createElement('div');pan.id='pan';pan.innerHTML=r.svg;stage.innerHTML='';stage.appendChild(pan);
  var s=pan.querySelector('svg');
  if(s){s.setAttribute('width','100%');s.setAttribute('height','100%');s.style.maxWidth='none';}
  if(C.zoom&&s)zoomable(pan);
  size();
},function(err){fail(String(err&&err.message||err));});
}catch(err){fail(String(err&&err.message||err));}
})();
''';
