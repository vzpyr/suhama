import 'package:material_ui/material_ui.dart';

class ReaderTextSource {
  const ReaderTextSource({
    required this.label,
    required this.content,
    this.description,
  });

  final String label;
  final String content;
  final String? description;
}

class TextPageSlice {
  const TextPageSlice({
    required this.lineStart,
    required this.lineEnd,
    required this.top,
    required this.height,
  });

  final int lineStart;
  final int lineEnd;
  final double top;
  final double height;
}

class TextSpread {
  const TextSpread(this.pageIndices);

  final List<int> pageIndices;

  bool get isDouble => pageIndices.length == 2;
}

List<TextSpread> buildTextSpreads({
  required int pageCount,
  required bool twoColumns,
}) {
  if (pageCount <= 0) {
    return const [];
  }
  if (!twoColumns) {
    return [
      for (int i = 0; i < pageCount; i++) TextSpread([i]),
    ];
  }
  final List<TextSpread> spreads = [];
  for (int i = 0; i < pageCount; i += 2) {
    if (i + 1 < pageCount) {
      spreads.add(TextSpread([i, i + 1]));
    } else {
      spreads.add(TextSpread([i]));
    }
  }
  return spreads;
}

List<TextPageSlice> groupTextLines({
  required List<double> lineHeights,
  required double pageHeight,
}) {
  if (lineHeights.isEmpty) {
    return const [];
  }
  final double limit = pageHeight > 0 ? pageHeight : 0;
  final List<TextPageSlice> pages = [];
  int start = 0;
  double pageTop = 0;
  double cursor = 0;
  double used = 0;

  for (int i = 0; i < lineHeights.length; i++) {
    final double raw = lineHeights[i];
    final double height = raw.isFinite && raw > 0 ? raw : 0;
    if (used > 0 && used + height > limit) {
      pages.add(
        TextPageSlice(lineStart: start, lineEnd: i, top: pageTop, height: used),
      );
      start = i;
      pageTop = cursor;
      used = 0;
    }
    used += height;
    cursor += height;
  }

  pages.add(
    TextPageSlice(
      lineStart: start,
      lineEnd: lineHeights.length,
      top: pageTop,
      height: used,
    ),
  );
  return pages;
}

List<TextPageSlice> paginateText(
  TextPainter painter, {
  required double pageHeight,
}) {
  final List<LineMetrics> metrics = painter.computeLineMetrics();
  return groupTextLines(
    lineHeights: [for (final LineMetrics metric in metrics) metric.height],
    pageHeight: pageHeight,
  );
}

const List<String> _englishSampleParagraphs = [
  '''
The harbor woke slowly under a sky the color of old pewter. Maya stood at the end of the eastern pier with a tin box of charcoal pencils tucked under one arm, watching the fishing boats return one by one. Each vessel carried a different shade of morning in its wake: rust red, bottle green, a pale ochre that vanished as soon as she tried to name it. She had come to the coast to draw the town before the autumn storms arrived, and she had promised herself that she would not leave until every street had found its way onto a page.
''',
  '''
Her room above the bakery smelled of yeast and salt. The floorboards tilted toward the window, and the window looked directly onto the clockmaker's shop, where a brass pendulum swung behind dusty glass from dawn until long after dusk. On her first night, Maya sat by the sill with a sketchbook on her knees and tried to capture the movement. The pendulum was too quick for her pencil, too steady for her imagination, and by midnight she had filled six sheets with nothing but curved lines and small impatient circles.
''',
  '''
On the third morning she met the clockmaker. He was an old man named Tomas who wore three watches on each wrist and refused to explain why. When Maya asked whether she might draw the shop, he opened the door wider and said that drawing was only another way of listening. Inside, every wall held clocks of different sizes, and none of them agreed. The oldest clock ran four minutes fast, the smallest ran eleven minutes slow, and a great moon-faced clock above the stairs had stopped altogether on a date Tomas would not reveal.
''',
  '''
Maya learned the rhythm of the town through its sounds. At six, the bakery shutters rattled open. At half past seven, the school bell rang twice because the rope was too long for a single pull. At noon, the ferry whistled from the western channel, and the gulls lifted from the roofs as if someone had shaken a white sheet over the water. She drew these moments in a narrow notebook, not the objects themselves but the spaces they left behind: a crooked doorway after the baker stepped out, a rope still trembling beneath the bell, a wake widening across the harbor.
''',
  '''
After a week, the woman who ran the fish market asked Maya to paint a sign for her stall. The request came with a basket of mussels and the firm opinion that artists should be useful. Maya accepted both. She spent the afternoon mixing blue and green on a board borrowed from the bakery, and by evening the sign read simply "Fresh catch" beneath a painted gull with one wing raised. It was not a perfect bird, but the fishmonger laughed with delight and hung it above the ice before the paint had fully dried.
''',
  '''
The storms arrived earlier than anyone expected. One evening the sky turned the bruised purple of a closing door, and the boats hurried home through a sea that seemed to breathe beneath them. Maya watched from the clockmaker's shop as rain struck the harbor in slanted silver lines. Tomas poured tea into two chipped cups and set a small clock on the counter between them. "When the weather is loud," he said, "people listen to smaller things." They sat in silence until the bells began to ring.
''',
  '''
By morning the storm had taken the roof from the net shed and pushed a fishing boat onto the shingle. Half the town gathered to pull it free, calling out rhythms that reminded Maya of the clockmaker's pendulums. She put her sketchbook aside and joined the line of hands. The rope burned her palms, the boat groaned, and then it moved. Everyone cheered without ceremony and went back to work. Maya did not draw that day. She discovered that some hours were meant to be carried rather than recorded.
''',
  '''
She returned to her sketches the next afternoon and found that the town looked different. The buildings she had drawn so carefully seemed too neat, too still, as though she had painted a photograph of a place rather than the place itself. She began again on fresh paper, leaving gaps where people had stood, smudging the corners of roofs, letting the edges of the docks run into the water. The drawings became looser and truer at the same time. Tomas looked at them and nodded once, which she had already learned was his highest praise.
''',
  '''
Weeks passed, and Maya realized she had stopped counting them. The bakery remembered her name, the schoolchildren waved from the lane, and the fishmonger saved the smallest crabs for her supper. She had filled three sketchbooks and started a fourth. The map of the town she had planned to make no longer interested her. A map told you how to go from one place to another, but it could not tell you how the air felt when the ferry sounded or why the clockmaker kept three watches on each wrist.
''',
  '''
One evening Tomas allowed her to wind the moon-faced clock. The key was heavy and cold, and the gears resisted before giving way with a soft click. "It stopped the night my sister left," he said. "I kept it wound anyway, because stopping it completely felt like an answer I was not ready to give." Maya turned the key twice more. The hands did not move, but somewhere deep in the case a spring tightened. She understood then that the shop was not a museum of time. It was a collection of ways to wait.
''',
  '''
Autumn brought a festival to the harbor. Lanterns hung from every window, boats carried paper flags along the channel, and someone set up a small stage beside the fountain. Maya was asked to draw the scene for a poster, which meant she had to finish it before the festival began. She worked through the night with bread crumbs in her sketchbook and ink on her sleeves. When the poster went up on the noticeboard, she stood in the crowd and listened to people guess which figure was meant to be whom.
''',
  '''
The sketchbooks filled slowly, then all at once. Maya found herself drawing ordinary things with unusual attention: the worn lip of the fountain, the baker's flour-marked apron, the way the clockmaker's shop door stuck in damp weather. She drew the ferry leaving at noon and the ferry returning at dusk, placing the two pictures side by side so that the same boat seemed to travel in both directions at once. A traveler who saw the pages asked if the town was truly so beautiful, and Maya said it was not, which was why she kept looking.
''',
  '''
Letters became part of her routine as well. She wrote to her brother in the capital every Sunday, describing the bakery's stubborn oven, the school bell with its long rope, and the clockmaker who claimed that a good day was simply one in which nobody hurried. Her brother wrote back about crowded trams, endless meetings, and the way winter arrived between buildings without ever touching the sky. Maya read his letters at the kitchen table, then drew small scenes in the margins before sending them on. She noticed that distance made both of them better observers, as though the town and the city sharpened under the attention of someone who was not there.
''',
  '''
The last week of autumn passed in a blur of warm afternoons and early evenings. Maya drew the clockmaker's shop at three different hours, watching the light move across the brass pendulum and the dust brighten above the stairs. She drew the ferry dock before sunrise, when the planks were slick and the water breathed quietly against the pilings. She drew the schoolyard during recess, all noise and motion, then the same yard after the children had gone home, when the ropes hung still and the windows held the last orange light. Each drawing felt less like a record and more like a conversation she was not yet ready to end.
''',
  '''
On the evening before she left, the fishmonger hung a string of small lanterns beside the painted gull. The baker brought a loaf still warm from the oven, and Tomas arrived with a folded map of the coast that he claimed was accurate except for the parts that mattered. They sat on overturned crates near the water while the tide crept closer to their shoes. Nobody asked Maya when she would return. Instead they told her which boat left on Tuesdays, which path stayed dry after rain, and where the best light fell in the early morning. She wrote none of it down, and remembered all of it.
''',
  '''
On her last morning, Maya packed her tin box by the window while the brass pendulum swung across the street. She had not decided what to do with the fourth sketchbook, which held mostly unfinished lines. Tomas came to the bakery doorway and waved one of his many wrists. She went downstairs, and he handed her the stopped clock, wrapped in a red cloth. "It is heavy," he said. "That will keep you from carrying too many other things." She laughed and nearly dropped it.
''',
  '''
The ferry carried her out past the breakwater, and the town shrank into a cluster of roofs the color of wet slate. Maya opened the fourth sketchbook and drew a small clock in the corner of the first page. Then she began to fill the space around it with the harbor, the bakery, and the long tilting lane, working quickly before the shapes could slip away. By the time the mainland appeared, the page held a place she knew she would return to, though she had not yet drawn the road.
''',
];

const List<String> _arabicSampleParagraphs = [
  '''
في بلدةٍ صغيرةٍ على ساحلٍ هادئ، كانت المكتبة تقف بين البحر والطريق الترابي، كأنها تحرس حكايات المدينة من الريح. في كل صباحٍ يفتح صاحبها النوافذ الخشبية، فتدخل رائحة الملح وتملأ الرفوف العالية. كان الناس يأتون لقراءة الأخبار، ثم يبقون لتبادل الحديث عن الصيادين والقمح والطقس، حتى تصير الغرفة الصغيرة ملجأً للجميع.
''',
  '''
ذات يومٍ وصلت مسافرةٌ تحمل حقيبةً جلديةً قديمةً ودفتراً بلا عنوان. سألت عن كتابٍ يتحدث عن الطرق التي لا تؤدي إلى مكان، فضحك أمين المكتبة وقال إن مثل هذه الكتب لا تُكتب بل تُعاش. جلس أمامها على كرسي خشبي، وأخذا يتحدثان حتى غابت الشمس خلف الجزر البعيدة.
''',
  '''
بدأت المسافرة تزور المكتبة كل مساء. كانت تكتب على هامش الدفتر أسماء المدن التي مرت بها، وترسم أمام كل اسم دائرة صغيرة. قال لها الأمين إن الدوائر تشبه المحطات، لكنها قد تصبح سجوناً إذا لم يجرؤ الإنسان على الخروج منها. نظرت إليه طويلاً ثم مسحت إحدى الدوائر، وابتسمت لأول مرة منذ أسابيع.
''',
  '''
في تلك الليلة هبت عاصفة قوية على الساحل. اهتزت النوافذ، وتسلل الماء من تحت الباب، فأسرع الرجلان إلى إنقاذ الكتب. وضعا المجلدات الثقيلة فوق الطاولات، وغطياها بالقماش الزيتي، ثم جلسا في الزاوية يشربان الشاي الساخن. قالت المسافرة إنها لم تخف يوماً من العاصفة، وإنما تخاف من أن تبقى وحدها بعد أن تهدأ.
''',
  '''
مع أول ضوءٍ خرجت الشمس من بين الغيوم، وظهر البحر واسعاً صافياً كصفحةٍ بيضاء. فتح أمين المكتبة النوافذ، وبدأ يرتب الكتب التي ابتلت. ساعدته المسافرة في تجفيف الصفحات ووضعها على الحبل خلف الباب. كانت الرائحة مزيجاً من الورق والحبر والملح، ورأى فيها شيئاً من الرحلة نفسها: أثرٌ قديمٌ لا يمحوه الماء.
''',
  '''
قبل الرحيل، أهداها كتاباً صغيراً بغلافٍ أزرق، وقال إنه لم يقرأه أحدٌ من قبل. فتحت الصفحة الأولى فوجدت خطاً واحداً بخط يده: الطريق لا يسأل من أين جئت، بل يسأل هل ما زلت تمشي. أغلقت الكتاب ووضعته في الحقيبة، ثم شكرته وانطلقت نحو الميناء.
''',
  '''
ظلت المكتبة قائمةً بين البحر والطريق، تفتح نوافذها كل صباحٍ وتستقبل الغرباء كما تستقبل الريح. وكان أمينها يجلس عند الباب يراقب السفن القادمة، متأكداً أن كل مسافرٍ يحمل في حقيبته صفحةً لم تُقرأ بعد، وحكايةً تنتظر أن تجد من يستمع إليها.
''',
];

List<ReaderTextSource> generateSampleTextSources({
  String chapterLabel = 'Chapter 1',
}) {
  return [
    ReaderTextSource(
      label: chapterLabel,
      description: 'Offline sample text',
      content: _englishSampleParagraphs
          .map((String p) => p.trim())
          .join('\n\n'),
    ),
    ReaderTextSource(
      label: 'Arabic sample',
      description: 'Offline RTL sample',
      content: _arabicSampleParagraphs.map((String p) => p.trim()).join('\n\n'),
    ),
  ];
}
