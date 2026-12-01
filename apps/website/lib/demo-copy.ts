import type { Locale } from "./locales";

type DemoCopy = {
  title: string; platforms: string; replay: string; reveal: string; paste: string; pasteHint: string; pasted: string; copiedHere: string; clipboardHint: string; exited: string; touchCopy: string;
  ocrAction: string; ocrScanning: string; ocrResult: string; ocrCopy: string; ocrCollect: string; ocrCollected: string; ocrSampleLabel: string; ocrSampleText: string; ocrPhotoText: string;
  floatAction: string; floatOpacity: string; floatClose: string; floatDragHint: string;
};
export const demoCopy: Record<Locale, DemoCopy> = {
  "zh-Hans": {
    title: "亲手试试", platforms: "演示平台", replay: "重新体验", reveal: "展开便签", paste: "粘贴到文档", pasteHint: "先点一张便签复制，再粘贴到这里。", pasted: "已放入演示文档", copiedHere: "演示内已复制", clipboardHint: "浏览器未允许复制到剪贴板，仍可粘贴到下面的演示文档。", exited: "已退出边签。点“重新体验”即可重新启动。", touchCopy: "点便签复制，再点文档里的粘贴",
    ocrAction: "提取文字 (OCR)", ocrScanning: "离线识别中…", ocrResult: "识别结果", ocrCopy: "复制文字", ocrCollect: "收为文字便签", ocrCollected: "已收为文字便签",
    ocrSampleLabel: "会议清单截图",
    ocrSampleText: "RimNote 发布会核对清单\n01 本机离线 OCR：按 Space 一键提取截图文字 · 零上传\n02 独立悬浮贴纸：按 F 拆出置顶悬浮窗 · 支持透明度调节\nVERIFY TOKEN: RIM-2026-8841-OCR",
    ocrPhotoText: "林间山丘 · 午后光线参考图\n色温 5600K · 建议作为背景氛围参考",
    floatAction: "独立悬浮", floatOpacity: "切换透明度", floatClose: "关闭悬浮窗", floatDragHint: "可拖动悬浮便签",
  },
  "zh-Hant": {
    title: "親手試試", platforms: "示範平台", replay: "重新體驗", reveal: "展開便箋", paste: "貼到文件", pasteHint: "先點一張便箋複製，再貼到這裡。", pasted: "已放入示範文件", copiedHere: "已在示範中複製", clipboardHint: "瀏覽器未允許複製到剪貼簿，仍可貼到下方的示範文件。", exited: "已結束邊籤。點「重新體驗」即可重新啟動。", touchCopy: "點便箋複製，再點文件裡的貼上",
    ocrAction: "擷取文字 (OCR)", ocrScanning: "離線辨識中…", ocrResult: "辨識結果", ocrCopy: "複製文字", ocrCollect: "收為文字便箋", ocrCollected: "已收為文字便箋",
    ocrSampleLabel: "會議清單截圖",
    ocrSampleText: "RimNote 發表會核對清單\n01 本機離線 OCR：按 Space 一鍵擷取截圖文字 · 零上傳\n02 獨立懸浮貼紙：按 F 拆出置頂懸浮窗 · 支援透明度調整\nVERIFY TOKEN: RIM-2026-8841-OCR",
    ocrPhotoText: "林間山丘 · 午後光線參考圖\n色溫 5600K · 建議作為背景氛圍參考",
    floatAction: "獨立懸浮", floatOpacity: "切換透明度", floatClose: "關閉懸浮窗", floatDragHint: "可拖動懸浮便箋",
  },
  en: {
    title: "Try it yourself", platforms: "Demo platform", replay: "Start again", reveal: "Show notes", paste: "Paste into document", pasteHint: "Copy a note, then paste it here.", pasted: "Added to the demo document", copiedHere: "Copied in this demo", clipboardHint: "Your browser blocked clipboard access. You can still paste into the demo document below.", exited: "RimNote has quit. Choose Start again to relaunch the demo.", touchCopy: "Copy a note, then tap Paste in the document",
    ocrAction: "Extract text (OCR)", ocrScanning: "Recognizing locally…", ocrResult: "Recognized text", ocrCopy: "Copy text", ocrCollect: "Pin as text note", ocrCollected: "Pinned as text note",
    ocrSampleLabel: "Spec screenshot",
    ocrSampleText: "RimNote Release Checklist\n01 Local offline OCR: Press Space to extract text · Zero uploads\n02 Floating sticky: Press F to detach with opacity control\nVERIFY TOKEN: RIM-2026-8841-OCR",
    ocrPhotoText: "Woodland hills · Afternoon lighting reference\n5600K warm daylight · Backdrop mood study",
    floatAction: "Float on screen", floatOpacity: "Cycle opacity", floatClose: "Close floating note", floatDragHint: "Drag floating note",
  },
  ja: {
    title: "ここで試す", platforms: "デモのOS", replay: "最初から試す", reveal: "メモを表示", paste: "書類にペースト", pasteHint: "メモをコピーして、ここにペースト。", pasted: "デモの書類に追加しました", copiedHere: "デモ内でコピー済み", clipboardHint: "ブラウザでコピーが許可されていません。下のデモ書類にはペーストできます。", exited: "RimNote を終了しました。「最初から試す」で再開できます。", touchCopy: "メモをコピーし、書類のペーストをタップ",
    ocrAction: "文字を抽出 (OCR)", ocrScanning: "オフライン認識中…", ocrResult: "抽出結果", ocrCopy: "文字をコピー", ocrCollect: "文字メモに追加", ocrCollected: "文字メモに追加しました",
    ocrSampleLabel: "仕様メモ画像",
    ocrSampleText: "RimNote リリースチェック\n01 オフライン OCR：Space で画像から文字を抽出\n02 独立フローティング：F で前面表示・透過度切替\nVERIFY TOKEN: RIM-2026-8841-OCR",
    ocrPhotoText: "森の丘 · 午後の光リファレンス\n5600K · 背景トーン参考",
    floatAction: "前面に浮かべる", floatOpacity: "透明度を切替", floatClose: "フローティングを閉じる", floatDragHint: "ドラッグで移動",
  },
  ko: {
    title: "직접 써 보세요", platforms: "데모 운영체제", replay: "다시 체험", reveal: "메모 펼치기", paste: "문서에 붙여넣기", pasteHint: "메모를 복사한 다음 여기에 붙여넣으세요.", pasted: "데모 문서에 추가했어요", copiedHere: "데모 안에서 복사됨", clipboardHint: "브라우저에서 클립보드 복사를 허용하지 않았어요. 아래 데모 문서에는 붙여넣을 수 있어요.", exited: "RimNote을 종료했어요. 다시 체험을 누르면 재시작해요.", touchCopy: "메모를 복사하고 문서에서 붙여넣기를 누르세요",
    ocrAction: "텍스트 추출 (OCR)", ocrScanning: "오프라인 인식 중…", ocrResult: "인식된 텍스트", ocrCopy: "텍스트 복사", ocrCollect: "텍스트 메모로 고정", ocrCollected: "텍스트 메모로 고정됨",
    ocrSampleLabel: "체크리스트 캡처",
    ocrSampleText: "RimNote 릴리스 체크리스트\n01 오프라인 OCR: Space로 이미지 텍스트 추출\n02 플로팅 스티커: F로 띄우고 투명도 조절\nVERIFY TOKEN: RIM-2026-8841-OCR",
    ocrPhotoText: "숲속 언덕 · 오후 채광 참고\n5600K · 배경 무드 레퍼런스",
    floatAction: "화면에 띄우기", floatOpacity: "투명도 전환", floatClose: "플로팅 닫기", floatDragHint: "드래그해서 이동",
  },
  es: {
    title: "Pruébalo aquí", platforms: "Sistema de la demo", replay: "Volver a empezar", reveal: "Mostrar notas", paste: "Pegar en el documento", pasteHint: "Copia una nota y pégala aquí.", pasted: "Añadido al documento de la demo", copiedHere: "Copiado en esta demo", clipboardHint: "El navegador bloqueó el portapapeles. Aún puedes pegar en el documento de abajo.", exited: "RimNote se ha cerrado. Pulsa Volver a empezar para abrir la demo.", touchCopy: "Copia una nota y toca Pegar en el documento",
    ocrAction: "Extraer texto (OCR)", ocrScanning: "Reconociendo en local…", ocrResult: "Texto reconocido", ocrCopy: "Copiar texto", ocrCollect: "Fijar como nota", ocrCollected: "Fijada como nota de texto",
    ocrSampleLabel: "Captura de lista",
    ocrSampleText: "RimNote Lista de lanzamiento\n01 OCR local sin conexión: pulsa Space para extraer texto\n02 Nota flotante: pulsa F para separar con control de opacidad\nVERIFY TOKEN: RIM-2026-8841-OCR",
    ocrPhotoText: "Colinas del bosque · Referencia de luz\n5600K · Estudio de ambiente",
    floatAction: "Flotar en pantalla", floatOpacity: "Cambiar opacidad", floatClose: "Cerrar nota flotante", floatDragHint: "Arrastra la nota flotante",
  },
};
