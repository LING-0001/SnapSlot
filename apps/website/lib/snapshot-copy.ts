import type {Locale} from './locales';
const zh={
 name:'边签',
 scenes:'核心亮点',
 more:'更多 LingLingLab 作品',
 download:'下载 macOS 版',
 headline:['把重要的内容，','留在眼前。'],
 description:'藏在屏幕顶边的极速便签槽。自动收截图、本机离线 OCR 提字、一键拆出悬浮窗。',
 see:'看看核心亮点',
 platform:'适用于 macOS 与 Windows',
 caption:'试一试：悬停顶边展开便签，拖入文档，或点击复制复用。',
 section:'三个你每天都会用到的本事。',
 sub:'克制、本机、零打扰，只在需要时出现。',
 features:[
  ['本机离线 OCR','按 Space 放大截图即可离线提取文字，完全在本机完成，不联网不上传。'],
  ['独立悬浮窗','按 F 把任意便签拆成置顶悬浮窗，支持滚轮缩放与透明度切换，对照参考不遮视线。'],
  ['顶边滑出，随手拖走','鼠标停在屏幕上沿即落出便签；支持 N 随手记、拖入顶边收取与整卡拖进文档。']
 ],
 tag:'离线 OCR · 独立悬浮窗 · 顶边便签槽。',
 back:'返回 LingLingLab 主站',
 support:'支持',
 source:'源码与许可',
 language:'选择语言',
 top:'回到顶部'
};
const en={
 name:'RimNote',
 scenes:'Highlights',
 more:'More LingLingLab works',
 download:'Download for macOS',
 headline:['Keep what matters,','right in sight.'],
 description:'A top-edge pin slot for your desktop. Auto-collect screenshots, extract text with offline OCR, and pop out floating windows.',
 see:'Explore highlights',
 platform:'For macOS & Windows',
 caption:'Try it: hover the top edge, drag a note into your document, or click to copy.',
 section:'Three things you will reach for every day.',
 sub:'Calm, local-first, and out of your way until you need it.',
 features:[
  ['Offline on-device OCR','Press Space on any screenshot to extract text completely offline—nothing ever leaves your device.'],
  ['Pop-out floating windows','Press F to detach any note above your apps, with scroll-wheel zoom and quick opacity toggle.'],
  ['Top-edge drop & drag','Hover the top rim to reveal notes, press N to jot a line, or drag cards straight into your work.']
 ],
 tag:'Offline OCR · Floating windows · Top-edge slot.',
 back:'Back to LingLingLab',
 support:'Support',
 source:'Source & license',
 language:'Language',
 top:'Back to top'
};
export const snapshotCopy:Record<Locale,typeof zh>={
 'zh-Hans':zh,
 'zh-Hant':{
  ...zh,
  name:'邊籤',
  scenes:'核心亮點',
  more:'更多 LingLingLab 作品',
  download:'下載 macOS 版',
  headline:['把重要的內容，','留在眼前。'],
  description:'藏在螢幕頂邊的極速便籤槽。自動收截圖、本機離線 OCR 提字、一鍵拆出懸浮窗。',
  see:'看看核心亮點',
  platform:'適用於 macOS 與 Windows',
  caption:'試一試：懸停頂邊展開便籤，拖入文件，或點擊複製重用。',
  section:'三個你每天都會用到的本事。',
  sub:'克制、本機、零打擾，只在需要時出現。',
  features:[
   ['本機離線 OCR','按 Space 放大截圖即可離線擷取文字，完全在本機完成，不連網不上傳。'],
   ['獨立懸浮窗','按 F 把任意便籤拆成置頂懸浮窗，支援滾輪縮放與透明度切換，對照參考不遮視線。'],
   ['頂邊滑出，隨手拖走','游標停在螢幕上沿即落出便籤；支援 N 隨手記、拖入頂邊收取與整卡拖進文件。']
  ],
  tag:'離線 OCR · 獨立懸浮窗 · 頂邊便籤槽。',
  back:'返回 LingLingLab 主站',
  support:'支援',
  source:'原始碼與授權',
  language:'選擇語言',
  top:'回到頂部'
 },
 en,
 ja:{
  ...en,
  scenes:'特徴',
  more:'LingLingLab の作品',
  download:'macOS 版をダウンロード',
  headline:['大切なものを、','いつでも目の前に。'],
  description:'画面上端に隠れるメモスロット。スクショ自動収集、オフライン OCR 文字抽出、独立フローティング窓に対応。',
  see:'特徴を見る',
  platform:'macOS・Windows 対応',
  caption:'画面上端からメモを開き、文書へドラッグまたはコピーして使えます。',
  section:'毎日手放せなくなる3つの機能。',
  sub:'すべて端末内で完結。必要なときだけ、すぐ手元に。',
  features:[
   ['端末内オフライン OCR','Space キーで画像を拡大し、オフラインのまま文字を抽出。外部送信はありません。'],
   ['独立フローティング窓','F キーでメモを別ウィンドウ化。ホイール拡大縮小や透過切り替えに対応します。'],
   ['上端から出し入れ自在','画面上端でサッと展開。N キーで即メモ、そのまま作業中のアプリへドラッグできます。']
  ],
  tag:'オフライン OCR・フローティング窓・上端スロット。',
  back:'LingLingLab に戻る',
  support:'サポート',
  source:'ソースとライセンス',
  language:'言語',
  top:'トップへ'
 },
 ko:{
  ...en,
  scenes:'핵심 기능',
  more:'LingLingLab 작품',
  download:'macOS 버전 다운로드',
  headline:['중요한 내용을,','바로 눈앞에.'],
  description:'화면 상단에 숨어 있는 빠른 메모 슬롯. 스크린샷 자동 수집, 오프라인 OCR 텍스트 추출, 독립 플로팅 창을 지원해요.',
  see:'핵심 기능 보기',
  platform:'macOS 및 Windows 지원',
  caption:'상단 가장자리에서 메모를 열어 문서로 끌어다 놓거나 복사해 보세요.',
  section:'매일 쓰게 되는 세 가지 핵심 기능.',
  sub:'로컬 전용, 방해 없이 필요할 때만 바로 나타나요.',
  features:[
   ['로컬 오프라인 OCR','Space 키로 스크린샷을 확대해 인터넷 없이 텍스트를 바로 추출해요.'],
   ['독립 플로팅 창','F 키로 메모를 항상 위 플로팅 창으로 분리하고 휠 확대·투명도를 조절할 수 있어요.'],
   ['상단 슬라이드 & 드래그','화면 상단에 커서를 대면 바로 열리고, N 키 빠른 메모와 문서 드래그를 지원해요.']
  ],
  tag:'오프라인 OCR · 플로팅 창 · 상단 메모 슬롯.',
  back:'LingLingLab으로 돌아가기',
  support:'지원',
  source:'소스 및 라이선스',
  language:'언어',
  top:'맨 위로'
 },
 es:{
  ...en,
  scenes:'Destacados',
  more:'Obras de LingLingLab',
  download:'Descargar para macOS',
  headline:['Capturas y texto,','siempre a la vista.'],
  description:'Un espacio en el borde superior de tu pantalla: recoge capturas, extrae texto con OCR sin conexión y abre ventanas flotantes.',
  see:'Ver destacados',
  platform:'Para macOS y Windows',
  caption:'Pasa el cursor por el borde superior, arrastra una nota al documento o cópiala.',
  section:'Tres funciones que usarás a diario.',
  sub:'Discreto, local y siempre listo cuando lo necesitas.',
  features:[
   ['OCR local sin conexión','Pulsa Space sobre una captura para extraer texto totalmente en tu equipo, sin subir nada.'],
   ['Ventanas flotantes','Pulsa F para separar una nota siempre visible con zoom con rueda y opacidad ajustable.'],
   ['Borde superior al instante','Asoma desde el borde, pulsa N para anotar algo rápido o arrastra la tarjeta a tu app.']
  ],
  tag:'OCR sin conexión · Ventanas flotantes · Borde superior.',
  back:'Volver a LingLingLab',
  support:'Soporte',
  source:'Código y licencia',
  language:'Idioma',
  top:'Volver arriba'
 }
};
type DeviceCopy = {download:string;experience:string;platform:string;devices:string;deviceText:string;mac:string;win:string;release:string;source:string;by:string};
export const snapshotDeviceCopy:Record<Locale,DeviceCopy>={
 'zh-Hans':{download:'下载边签',experience:'亲手试一试',platform:'macOS 与 Windows',devices:'在你的桌面上，留住需要的内容。',deviceText:'选择适合你的版本，把参考资料带回自己的工作桌面。',mac:'下载 macOS 版',win:'下载 Windows 版',release:'版本与更新记录',source:'在 GitHub 查看源码',by:'来自 LingLingLab'},
 'zh-Hant':{download:'下載邊籤',experience:'親手試一試',platform:'macOS 與 Windows',devices:'在你的桌面上，留住需要的內容。',deviceText:'選擇適合你的版本，把參考資料帶回自己的工作桌面。',mac:'下載 macOS 版',win:'下載 Windows 版',release:'版本與更新記錄',source:'在 GitHub 查看原始碼',by:'來自 LingLingLab'},
 en:{download:'Get RimNote',experience:'Try it yourself',platform:'macOS & Windows',devices:'Your references. On your desktop.',deviceText:'Choose your version and keep what you need beside your work.',mac:'Download for macOS',win:'Download for Windows',release:'Releases & updates',source:'View source on GitHub',by:'By LingLingLab'},
 ja:{download:'ダウンロード',experience:'実際に試す',platform:'macOS・Windows 対応',devices:'必要なものを、あなたのデスクトップに。',deviceText:'お使いのパソコンに合ったバージョンを選んで、作業のそばに資料を。',mac:'macOS 版をダウンロード',win:'Windows 版をダウンロード',release:'バージョンと更新履歴',source:'GitHub でソースを見る',by:'LingLingLab の製品'},
 ko:{download:'다운로드',experience:'직접 사용해 보기',platform:'macOS 및 Windows',devices:'내 데스크톱에, 필요한 내용을.',deviceText:'내 컴퓨터에 맞는 버전을 선택하고 참고 자료를 작업 곁에 두세요.',mac:'macOS 버전 다운로드',win:'Windows 버전 다운로드',release:'버전 및 업데이트',source:'GitHub에서 소스 보기',by:'LingLingLab의 제품'},
 es:{download:'Descargar',experience:'Pruébalo',platform:'macOS y Windows',devices:'Tus referencias, en tu escritorio.',deviceText:'Elige tu versión y ten lo que necesitas junto a tu trabajo.',mac:'Descargar para macOS',win:'Descargar para Windows',release:'Versiones y novedades',source:'Ver código en GitHub',by:'Un producto de LingLingLab'}
};
