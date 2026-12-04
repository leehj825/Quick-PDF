import 'package:flutter/widgets.dart';

const supportedLangs = ['ko', 'en', 'ja', 'es'];

const _s = <String, Map<String, String>>{
  'ko': {
    'title': '사진 → PDF 묶기', 'emptyTitle': '사진을 고르거나 서류를 스캔해 1초 만에 PDF로 묶어보세요.',
    'emptySub': '모든 작업은 기기 안에서 안전하게 처리됩니다.', 'gallery': '갤러리에서 선택', 'scan': '카메라 스캔',
    'recent': '최근 PDF', 'total': '총 {n}장', 'add': '추가', 'filename': '파일명', 'filter': '문서 필터',
    'fOriginal': '원본', 'fVivid': '문서 선명', 'fMono': '문서 흑백', 'quality': '이미지 압축',
    'qHigh': '고화질', 'qStd': '표준', 'qLow': '저용량', 'estimate': '예상 용량', 'pageSize': '페이지 크기',
    'letter': 'Letter', 'a4': 'A4', 'original': '원본 크기', 'margin': '여백', 'make': 'PDF 만들기',
    'progress': '{a} / {b} 페이지 변환 중...', 'done': '변환 완료!', 'share': '바로 공유하기',
    'open': 'PDF 열기', 'home': '홈으로', 'pages': '{n}페이지', 'error': '변환 중 오류가 발생했어요.', 'delete': '삭제', 'confirmDel': '이 PDF를 삭제할까요?', 'cancel': '취소',
    'brightness': '밝기', 'contrast': '대비', 'rotate': '90° 회전', 'crop': '자르기', 'reset': '초기화', 'apply': '적용',
    'cropTitle': '자르기', 'noScan': '스캔을 완료하지 못했어요.',
    'modeKeepText': '글자 유지', 'modeImages': '이미지로 변환', 'modeImagesNote': '페이지를 이미지로 바꿔 더 작게 만들어요. 글자는 이미지가 되어 선택할 수 없어요(텍스트 인식을 켜면 영어는 다시 검색돼요).', 'estimating': '예상 용량 계산 중…', 'estimateLine': '예상 용량: {a} → ≈{b} ({p}% 감소)', 'estimateNoGain': '이 방식으로는 거의 줄지 않을 것 같아요. "이미지로 변환"을 써 보세요.', 'estimateBigger': '이미지로 바꾸면 원본({a})보다 커져요(≈{b}). 이 경우 원본을 그대로 저장해요.', 'shrinkDetails': '이미지 {total}개 중 {done}개 줄임 (JPEG 아님·미지원 {ot}개, 이미 작음 {sm}개)', 'shrinkTip': '아직 크다면 "이미지로 변환"을 선택해 보세요. 더 작아지지만 글자는 이미지가 돼요.', 'biggerKept': '이미지로 바꾸면 더 커져서 원본({a})을 그대로 저장했어요.', 'loadingPages': '페이지 불러오는 중… {a} / {b}',
    'shrinkPdf': '용량 줄이기 (글자 유지)', 'shrinkPdfSub': 'PDF 안의 이미지만 줄여요. 글자와 벡터는 그대로예요.', 'shrinking': '용량 줄이는 중...', 'reducedFromTo': '용량 {a} → {b} ({p}% 감소)', 'noGain': '줄일 수 있는 이미지가 없어서 원본 그대로 저장했어요. (글자만 있는 PDF는 이미 작아요)',
    'rewardTitle': '광고 보고 이번 한 번 사용', 'rewardDesc': '짧은 광고를 끝까지 보면 이번 PDF 한 번 쓸 수 있어요. 변환이 끝나야 소모되고, 쓰지 않으면 남아 있어요.', 'rewardReasonOcr': '텍스트 인식은 광고를 보고 이번 한 번 쓸 수 있어요.', 'watchAd': '광고 보고 사용', 'adNotReady': '광고를 불러올 수 없어요. 인터넷 연결을 확인하고 다시 시도해 주세요.', 'adUnlock': '광고 보고 1회 사용',
    'importPdf': 'PDF 가져오기', 'pdfMergeNote': 'PDF만 합칠 때는 원본 그대로 합쳐요. 화질·글자는 바뀌지 않아요.', 'pdfEncrypted': '비밀번호가 있는 PDF는 아직 지원하지 않아요.', 'pdfFailed': 'PDF를 열 수 없어요.', 'rotateShort': '회전',
    'ocr': '텍스트 인식 (검색 가능한 PDF)', 'ocrSub': '영어 · 글자 검색·복사 가능. 변환이 조금 느려져요', },
  'en': {
    'title': 'Photos → PDF', 'emptyTitle': 'Pick photos or scan documents and bundle them into a PDF in 1 second.',
    'emptySub': 'Everything is processed safely on your device.', 'gallery': 'Gallery', 'scan': 'Scan',
    'recent': 'Recent PDFs', 'total': '{n} pages', 'add': 'Add', 'filename': 'File name', 'filter': 'Document filter',
    'fOriginal': 'Original', 'fVivid': 'Vivid', 'fMono': 'B&W', 'quality': 'Compression',
    'qHigh': 'High', 'qStd': 'Standard', 'qLow': 'Small', 'estimate': 'Estimated size', 'pageSize': 'Page size',
    'letter': 'Letter', 'a4': 'A4', 'original': 'Original', 'margin': 'Margin', 'make': 'Create PDF',
    'progress': 'Converting page {a} / {b}...', 'done': 'Done!', 'share': 'Share now',
    'open': 'Open PDF', 'home': 'Home', 'pages': '{n} pages', 'error': 'Conversion failed.', 'delete': 'Delete', 'confirmDel': 'Delete this PDF?', 'cancel': 'Cancel',
    'brightness': 'Brightness', 'contrast': 'Contrast', 'rotate': 'Rotate 90°', 'crop': 'Crop', 'reset': 'Reset', 'apply': 'Apply',
    'cropTitle': 'Crop', 'noScan': 'Scan was not completed.',
    'modeKeepText': 'Keep text', 'modeImages': 'Convert to images', 'modeImagesNote': 'Pages are turned into images for a smaller file. Text becomes part of the image and cannot be selected (turn on text recognition to make English searchable again).', 'estimating': 'Estimating size…', 'estimateLine': 'Estimated: {a} → ≈{b} ({p}% smaller)', 'estimateNoGain': 'This option is unlikely to shrink this PDF. Try "Convert to images".', 'estimateBigger': 'Converting to images would be bigger than the original ({a}), about {b}. The original would be kept.', 'shrinkDetails': '{done} of {total} images shrunk ({ot} not JPEG or unsupported, {sm} already small)', 'shrinkTip': 'Still large? Choose "Convert to images" for a smaller file; text becomes an image.', 'biggerKept': 'Converting to images would have been bigger, so the original ({a}) was kept.', 'loadingPages': 'Loading pages… {a} / {b}',
    'shrinkPdf': 'Reduce file size (keeps text)', 'shrinkPdfSub': 'Only the images inside the PDF are shrunk. Text and vector graphics stay as they are.', 'shrinking': 'Reducing size...', 'reducedFromTo': 'Size {a} → {b} ({p}% smaller)', 'noGain': 'No images could be shrunk, so it was saved as is. (Text-only PDFs are already small.)',
    'rewardTitle': 'Watch an ad to use once', 'rewardDesc': 'Watch a short ad to use this once. It is only used up when a conversion finishes; unused credit is kept.', 'rewardReasonOcr': 'Text recognition can be used once after watching an ad.', 'watchAd': 'Watch ad', 'adNotReady': 'Could not load an ad. Check your connection and try again.', 'adUnlock': 'Watch an ad for 1 use',
    'importPdf': 'Import PDF', 'pdfMergeNote': 'Merging PDFs only: pages are combined as-is. Quality and text stay unchanged.', 'pdfEncrypted': 'Password-protected PDFs are not supported yet.', 'pdfFailed': 'Could not open this PDF.', 'rotateShort': 'Rotate',
    'ocr': 'Text recognition (searchable PDF)', 'ocrSub': 'English only · search & copy text. Conversion is a bit slower', },
  'ja': {
    'title': '写真 → PDF', 'emptyTitle': '写真を選ぶか書類をスキャンして、1秒でPDFにまとめましょう。',
    'emptySub': 'すべての処理は端末内で安全に行われます。', 'gallery': 'ギャラリーから選択', 'scan': 'スキャン',
    'recent': '最近のPDF', 'total': '全{n}枚', 'add': '追加', 'filename': 'ファイル名', 'filter': '書類フィルター',
    'fOriginal': '元の色', 'fVivid': '鮮明', 'fMono': '白黒', 'quality': '画像圧縮',
    'qHigh': '高画質', 'qStd': '標準', 'qLow': '低容量', 'estimate': '予想サイズ', 'pageSize': 'ページサイズ',
    'letter': 'Letter', 'a4': 'A4', 'original': '元のサイズ', 'margin': '余白', 'make': 'PDFを作成',
    'progress': '{a} / {b} ページ変換中...', 'done': '変換完了!', 'share': '今すぐ共有',
    'open': 'PDFを開く', 'home': 'ホームへ', 'pages': '{n}ページ', 'error': '変換中にエラーが発生しました。', 'delete': '削除', 'confirmDel': 'このPDFを削除しますか?', 'cancel': 'キャンセル',
    'brightness': '明るさ', 'contrast': 'コントラスト', 'rotate': '90°回転', 'crop': 'トリミング', 'reset': 'リセット', 'apply': '適用',
    'cropTitle': 'トリミング', 'noScan': 'スキャンが完了しませんでした。',
    'modeKeepText': '文字を保持', 'modeImages': '画像に変換', 'modeImagesNote': 'ページを画像に変えてより小さくします。文字は画像になり選択できません(文字認識をオンにすると英語は再び検索できます)。', 'estimating': '予想容量を計算中…', 'estimateLine': '予想: {a} → 約{b}({p}%減)', 'estimateNoGain': 'この方法ではほとんど小さくならなさそうです。「画像に変換」をお試しください。', 'estimateBigger': '画像にすると元({a})より大きくなります(約{b})。その場合は元のまま保存します。', 'shrinkDetails': '画像{total}枚中{done}枚を縮小(JPEG以外・非対応{ot}枚、すでに小さい{sm}枚)', 'shrinkTip': 'まだ大きい場合は「画像に変換」をお試しください。小さくなりますが、文字は画像になります。', 'biggerKept': '画像にすると大きくなるため、元({a})のまま保存しました。', 'loadingPages': 'ページを読み込み中… {a} / {b}',
    'shrinkPdf': '容量を減らす(文字はそのまま)', 'shrinkPdfSub': 'PDF内の画像だけを小さくします。文字とベクターはそのままです。', 'shrinking': '容量を減らしています...', 'reducedFromTo': '容量 {a} → {b}({p}%減)', 'noGain': '縮小できる画像がなかったため、そのまま保存しました。(文字だけのPDFはもともと小さいです)',
    'rewardTitle': '広告を見て1回使う', 'rewardDesc': '短い広告を最後まで見ると、今回1回だけ使えます。変換が終わると消費され、使わなければ残ります。', 'rewardReasonOcr': '文字認識は広告を見ると1回使えます。', 'watchAd': '広告を見る', 'adNotReady': '広告を読み込めません。接続を確認してもう一度お試しください。', 'adUnlock': '広告を見て1回使う',
    'importPdf': 'PDFを取り込む', 'pdfMergeNote': 'PDFだけを結合する場合は元のまま結合します。画質や文字は変わりません。', 'pdfEncrypted': 'パスワード付きPDFにはまだ対応していません。', 'pdfFailed': 'このPDFを開けません。', 'rotateShort': '回転',
    'ocr': '文字認識 (検索可能なPDF)', 'ocrSub': '英語のみ・文字の検索とコピーが可能。変換が少し遅くなります', },
  'es': {
    'title': 'Fotos → PDF', 'emptyTitle': 'Elige fotos o escanea documentos y únelos en un PDF en 1 segundo.',
    'emptySub': 'Todo se procesa de forma segura en tu dispositivo.', 'gallery': 'Galería', 'scan': 'Escanear',
    'recent': 'PDF recientes', 'total': '{n} páginas', 'add': 'Añadir', 'filename': 'Nombre', 'filter': 'Filtro de documento',
    'fOriginal': 'Original', 'fVivid': 'Nítido', 'fMono': 'B/N', 'quality': 'Compresión',
    'qHigh': 'Alta', 'qStd': 'Estándar', 'qLow': 'Ligera', 'estimate': 'Tamaño estimado', 'pageSize': 'Tamaño de página',
    'letter': 'Carta', 'a4': 'A4', 'original': 'Original', 'margin': 'Margen', 'make': 'Crear PDF',
    'progress': 'Convirtiendo página {a} / {b}...', 'done': '¡Listo!', 'share': 'Compartir ahora',
    'open': 'Abrir PDF', 'home': 'Inicio', 'pages': '{n} páginas', 'error': 'Error al convertir.', 'delete': 'Eliminar', 'confirmDel': '¿Eliminar este PDF?', 'cancel': 'Cancelar',
    'brightness': 'Brillo', 'contrast': 'Contraste', 'rotate': 'Girar 90°', 'crop': 'Recortar', 'reset': 'Restablecer', 'apply': 'Aplicar',
    'cropTitle': 'Recortar', 'noScan': 'El escaneo no se completó.',
    'modeKeepText': 'Conservar texto', 'modeImages': 'Convertir en imágenes', 'modeImagesNote': 'Las páginas se convierten en imágenes para un archivo más pequeño. El texto pasa a ser parte de la imagen y no se puede seleccionar (activa el reconocimiento de texto para volver a poder buscar en inglés).', 'estimating': 'Calculando tamaño…', 'estimateLine': 'Estimado: {a} → ≈{b} ({p}% menos)', 'estimateNoGain': 'Es poco probable que esta opción reduzca este PDF. Prueba "Convertir en imágenes".', 'estimateBigger': 'Convertir en imágenes sería más grande que el original ({a}), unos {b}. Se conservaría el original.', 'shrinkDetails': '{done} de {total} imágenes reducidas ({ot} no JPEG o no compatibles, {sm} ya pequeñas)', 'shrinkTip': '¿Sigue siendo grande? Elige "Convertir en imágenes" para un archivo menor; el texto pasa a ser una imagen.', 'biggerKept': 'Convertir en imágenes habría sido más grande, así que se conservó el original ({a}).', 'loadingPages': 'Cargando páginas… {a} / {b}',
    'shrinkPdf': 'Reducir el tamaño (conserva el texto)', 'shrinkPdfSub': 'Solo se reducen las imágenes del PDF. El texto y los gráficos vectoriales no cambian.', 'shrinking': 'Reduciendo el tamaño...', 'reducedFromTo': 'Tamaño {a} → {b} ({p}% menos)', 'noGain': 'No había imágenes que reducir, así que se guardó tal cual. (Los PDF de solo texto ya son pequeños.)',
    'rewardTitle': 'Mira un anuncio para usarlo una vez', 'rewardDesc': 'Mira un anuncio corto para usarlo esta vez. Solo se gasta al terminar una conversión; si no lo usas, se conserva.', 'rewardReasonOcr': 'El reconocimiento de texto se puede usar una vez tras ver un anuncio.', 'watchAd': 'Ver anuncio', 'adNotReady': 'No se pudo cargar un anuncio. Revisa tu conexión e inténtalo de nuevo.', 'adUnlock': 'Ver anuncio para 1 uso',
    'importPdf': 'Importar PDF', 'pdfMergeNote': 'Al unir solo PDF, las páginas se combinan tal cual. La calidad y el texto no cambian.', 'pdfEncrypted': 'Los PDF con contraseña aún no son compatibles.', 'pdfFailed': 'No se pudo abrir este PDF.', 'rotateShort': 'Girar',
    'ocr': 'Reconocimiento de texto (PDF con búsqueda)', 'ocrSub': 'Solo inglés · buscar y copiar texto. La conversión es algo más lenta', },
};

class S {
  S(this.lang);
  final String lang;

  static S of(BuildContext context) {
    final code = Localizations.localeOf(context).languageCode;
    return S(supportedLangs.contains(code) ? code : 'en');
  }

  String call(String key, [Map<String, Object> args = const {}]) {
    var v = _s[lang]![key] ?? _s['en']![key] ?? key;
    args.forEach((k, val) => v = v.replaceAll('{$k}', '$val'));
    return v;
  }
}
