import 'library.dart';

// Labels follow GATE Overflow's CS numbering, which can differ from the
// question number in the full booklet that includes General Aptitude.
const practiceQuestions = [
  (
    '2026 S2 Q1',
    'https://gateoverflow.in/523146/gate-cse-2026-set-2-question-1',
  ),
  (
    '2017 S2 Q21',
    'https://gateoverflow.in/118278/gate-cse-2017-set-2-question-21',
  ),
  ('2018 Q1', 'https://gateoverflow.in/204075/gate-cse-2018-question-1'),
  (
    '2024 S2 Q50',
    'https://gateoverflow.in/422847/gate-cse-2024-set-2-question-50',
  ),
  ('2022 Q35', 'https://gateoverflow.in/371901/gate-cse-2022-question-35'),
  (
    '2021 S2 Q25',
    'https://gateoverflow.in/357515/gate-cse-2021-set-2-question-25',
  ),
  ('2018 Q44', 'https://gateoverflow.in/204119/gate-cse-2018-question-44'),
  (
    '2021 S2 Q10',
    'https://gateoverflow.in/357530/gate-cse-2021-set-2-question-10',
  ),
  (
    '2024 S2 Q29',
    'https://gateoverflow.in/422868/gate-cse-2024-set-2-question-29',
  ),
  (
    '2025 S1 Q8',
    'https://gateoverflow.in/460072/gate-cse-2025-set-1-question-8',
  ),
  (
    '2025 S2 Q33',
    'https://gateoverflow.in/460802/gate-cse-2025-set-2-question-33',
  ),
  (
    '2017 S1 Q54',
    'https://gateoverflow.in/118748/gate-cse-2017-set-1-question-54',
  ),
  ('2022 Q54', 'https://gateoverflow.in/371882/gate-cse-2022-question-54'),
  ('2019 Q15', 'https://gateoverflow.in/302833/gate-cse-2019-question-15'),
  (
    '2025 S1 Q36',
    'https://gateoverflow.in/460044/gate-cse-2025-set-1-question-36',
  ),
  (
    '2016 S1 Q23',
    'https://gateoverflow.in/39646/gate-cse-2016-set-1-question-23',
  ),
  (
    '2026 S1 Q46',
    'https://gateoverflow.in/523034/gate-cse-2026-set-1-question-46',
  ),
];

enum ShelfOrder {
  basic('Basic sequence'),
  recommended('Recommended ranking'),
  completed('Most completed first'),
  fewDone('Fewest completed first'),
  remaining('Most remaining first'),
  fewLeft('Fewest remaining first'),
  ratio('Highest percentage first'),
  published('Published ratings'),
  imported('Import order');

  const ShelfOrder(this.label);
  final String label;
}

class Course {
  final String title,
      provider,
      subject,
      confidence,
      why,
      check,
      pyq,
      rating,
      source,
      url;
  final int step, rank;
  final int? imported;
  const Course(
    this.title,
    this.provider,
    this.imported,
    this.step,
    this.rank,
    this.subject,
    this.confidence,
    this.why,
    this.check,
    this.pyq,
    this.rating,
    this.source,
    this.url,
  );
  bool get primary => rank <= 17;
  bool get reverse => provider == 'Pankaj Sharma';
  String get role => primary
      ? 'Primary'
      : rank == 25
      ? 'Optional practice'
      : rank >= 22
      ? 'Revision'
      : 'Supplement';
  String get label => subject.split(' · ').first;
}

const gateCourses = <Course>[
  Course(
    "Logic (from Discrete Maths)",
    "Amit Khurana",
    66,
    1,
    3,
    "Logic · §1",
    "Moderate",
    "Quantifiers appear in a Khurana lesson. Your review also found explicit logic titles. Start here for proofs, circuits and database queries.",
    "Propositions, equivalence, implication and first-order predicates.",
    "Negate nested quantifiers, test validity and translate English to formulas.",
    "",
    "Lesson example",
    "https://www.youtube.com/watch?v=svG63KET6A8",
  ),
  Course(
    "Discrete Mathematics",
    "Gate Smashers",
    26,
    2,
    10,
    "Discrete structures · §1",
    "Limited",
    "The outline lists set relations. Use it selectively between logic and graph theory. The single review carries little weight.",
    "Sets, maps, relations, partial orders and lattices. Check monoids and groups separately. Logic depth is unverified.",
    "Count functions and equivalence classes, draw Hasse diagrams, identify joins, meets and group axioms.",
    "5.0 · 1 review",
    "Class Central · 5.0 · 1 review",
    "https://www.classcentral.com/course/youtube-discrete-mathematics-46802",
  ),
  Course(
    "Combinatorics (from Discrete Maths)",
    "Amit Khurana",
    69,
    3,
    4,
    "Counting · §1",
    "Moderate",
    "A Khurana lesson works on generating functions. Counting prepares you for probability and algorithm analysis.",
    "Counting methods, recurrences and generating functions. Check whether the linked lesson is in this import.",
    "Inclusion–exclusion, constrained arrangements, recurrence solutions and coefficient extraction.",
    "",
    "Lesson example",
    "https://www.youtube.com/watch?v=B_TF1WJ6XfQ",
  ),
  Course(
    "Graph Theory (from Discrete Maths)",
    "Amit Khurana",
    45,
    4,
    2,
    "Graph theory · §1",
    "Moderate",
    "Khurana has a matching lesson. Your title review also found colouring. Prefer this route over two full graph courses.",
    "Connectivity, matching and colouring. Keep traversal algorithms for DAA.",
    "Find bridges and components, distinguish maximal from maximum matching, bound the chromatic number.",
    "",
    "Lesson example",
    "https://www.youtube.com/watch?v=jdTkI2332I4",
  ),
  Course(
    "Linear Algebra",
    "Gate Smashers",
    22,
    5,
    14,
    "Linear algebra · §1",
    "Limited",
    "An eigenvector lesson supports the choice. This is the only dedicated import. LU is unconfirmed, not proven absent.",
    "Matrices, determinants, linear systems, eigenpairs and LU factorization. Verify when row exchanges are needed.",
    "Determine rank and consistency, recover eigenvalues from trace and determinant, factor a small matrix and solve Ly=b then Ux=y.",
    "",
    "Lesson example",
    "https://www.youtube.com/watch?v=Sm723KNlSjo",
  ),
  Course(
    "Calculus by Umesh Dhande Sir",
    "Umesh Dhande",
    32,
    6,
    15,
    "Calculus · §1",
    "Limited",
    "A GATE Academy lesson addresses the mean value theorem. Use calculus before continuous distributions. Exact playlist membership is uncertain.",
    "Limits, continuity, differentiability, extrema, the mean value theorem and integration.",
    "Test a piecewise function at a boundary, locate extrema, check theorem hypotheses and evaluate definite integrals.",
    "",
    "Lesson example",
    "https://www.youtube.com/watch?v=7PKnTAJ0C38",
  ),
  Course(
    "Probability and Statistics (Complete Playlist)",
    "Gate Smashers",
    44,
    7,
    13,
    "Probability · §1",
    "Limited",
    "A Bayes lesson is a direct topic signal. Use counting for discrete cases and integration for densities.",
    "Random variables, conditioning, Bayes, mean, median, mode and standard deviation. Check uniform, Gaussian, exponential, Poisson and binomial models individually.",
    "Compute a posterior, normalize a density, find expectation and variance, and select the correct distribution.",
    "",
    "Lesson example",
    "https://www.youtube.com/watch?v=WOYylyjkq_g",
  ),
  Course(
    "Pankaj Sharma Sir | Complete C Programming Course for GATE & Placement",
    "Pankaj Sharma",
    39,
    8,
    12,
    "C programming · §4",
    "Limited",
    "Provisional primary for the GATE-oriented series. Start at Part 01, at the end of the reversed import. Skip placement-only extras. No evidence of superiority over the alternative.",
    "C execution, pointers, arrays, call frames and recursion. Verify that code tracing goes beyond syntax.",
    "Trace pointer arithmetic, aliasing, scope and recursion output. Distinguish defined behavior from undefined expressions.",
    "",
    "Lesson example",
    "https://www.youtube.com/watch?v=SmoUAjJrxjQ",
  ),
  Course(
    "Data Structure",
    "Gate Smashers",
    67,
    9,
    8,
    "Data structures · §4",
    "Moderate",
    "A worked BST insertion and traversal lesson is relevant. Apply C pointers and recursion before moving to complexity.",
    "Arrays, stacks, queues, linked lists, trees, BSTs, binary heaps and graph representations.",
    "Simulate stack and queue operations, reconstruct trees, heapify an array and compare adjacency list and matrix costs.",
    "",
    "Lesson example",
    "https://www.youtube.com/watch?v=sXABdGalFNg",
  ),
  Course(
    "Design and Analysis of algorithms (DAA)",
    "Gate Smashers",
    79,
    10,
    1,
    "Algorithms · §5",
    "Moderate",
    "The catalogue shows recurrences and greedy examples. It has the largest verified review sample here, still only seven. Use after counting, graphs and data structures.",
    "Worst-case time and space, search, sort, hashing, divide-and-conquer, greedy methods, dynamic programming, graph traversal, MSTs and shortest paths.",
    "Trace hash probes and partitions, solve recurrences, compare greedy and DP choices, trace BFS/DFS, Kruskal, Prim and shortest paths.",
    "4.7 · 7 reviews",
    "Class Central · 4.7 · 7 reviews",
    "https://www.classcentral.com/course/youtube-design-and-analysis-of-algorithms-daa-46806",
  ),
  Course(
    "Digital Logic for GATE – Complete Playlist",
    "Amit Khurana",
    176,
    11,
    6,
    "Digital logic · §2",
    "Moderate",
    "A candidate lists Khurana for digital logic and a separate K-map lesson corroborates relevant teaching. Neither verifies all 176 items.",
    "Boolean simplification by algebra, K-map and tabulation, combinational and sequential design, fixed and floating arithmetic. Verify tabulation explicitly.",
    "Minimize with don’t-cares, group prime implicants, design a multiplexer, trace a counter and compute overflow or rounding.",
    "",
    "Lesson example",
    "https://www.youtube.com/watch?v=NMJWehtHYtE",
  ),
  Course(
    "COA 2.0 | GATE 2022 | Vishvadeep Gothi",
    "Vishvadeep Gothi",
    70,
    12,
    7,
    "Architecture · §3",
    "Moderate",
    "An identifiable COA 2.0 lesson covers locality and cache. Use digital logic first. Audit this older edition against 2027 rather than assuming it still covers everything.",
    "Instruction formats and addressing, ALU design, hardwired and microprogrammed control, memory interfacing, cache and hierarchy, interrupts, DMA, pipelines and hazards.",
    "Calculate address bits, control word size, chip selects, cache tags and AMAT. Count DMA cycles and pipeline stalls.",
    "",
    "Lesson example",
    "https://www.youtube.com/watch?v=ztSaBJ2GL0s",
  ),
  Course(
    "Operating System (Complete Playlist)",
    "Gate Smashers",
    92,
    13,
    9,
    "Operating systems · §8",
    "Moderate",
    "The catalogue shows CPU scheduling and semaphores. Memory hierarchy and interrupts help. IPC remains a question even if synchronization is present.",
    "System calls, processes, threads, IPC, synchronization, deadlocks, CPU and I/O scheduling, virtual memory and files. Check pipes, shared memory and messages.",
    "Trace fork and pipe behavior, semaphore interleavings, safe sequences, scheduling, page faults and inode capacity.",
    "",
    "Class Central · outline, 0 reviews",
    "https://www.classcentral.com/course/youtube-operating-system-complete-playlist-46808",
  ),
  Course(
    "Theory of Computation (TOC) for GATE – Complete Playlist",
    "Amit Khurana",
    157,
    14,
    5,
    "Theory of computation · §6",
    "Moderate",
    "One candidate lists Khurana for TOC. This is a provisional depth-first choice, not a measured preference. Check a proof lesson before committing.",
    "Regular expressions, finite automata, regular and context-free languages, grammars, PDAs, pumping arguments, Turing machines and undecidability.",
    "Minimize a DFA, test language closure, construct a PDA, choose a pumping witness and classify decidability.",
    "",
    "GATE Overflow · one candidate’s 2025 resource list",
    "https://gateoverflow.in/blog/16935/gate-cse-air-215-2025-strategy-mistakes-free-resources-rank",
  ),
  Course(
    "Compiler Design (Complete Playlist)",
    "Gate Smashers",
    39,
    15,
    16,
    "Compilers · §7",
    "Limited",
    "The outline supports lexing and multiple parsers. Use after TOC. One review is weak evidence for quality, especially for the back end.",
    "Lexing, parsing, syntax-directed translation, runtime environments, intermediate code and local optimization. Verify constant propagation, liveness and common subexpression elimination.",
    "Construct FIRST/FOLLOW and LR items, trace attributes and activation records, build three-address code and solve live-variable equations.",
    "5.0 · 1 review",
    "Class Central · 5.0 · 1 review",
    "https://www.classcentral.com/course/youtube-compiler-design-complete-playlist-46803",
  ),
  Course(
    "Databases (DBMS) for GATE – Complete Playlist",
    "Amit Khurana",
    225,
    16,
    11,
    "Databases · §9",
    "Moderate",
    "Khurana has a worked tuple-calculus PYQ, a useful depth signal. Use logic, sets and trees first. Sample before committing to this long series.",
    "ER and relational models, algebra, tuple calculus, SQL, constraints, normal forms, file organization, B/B+ indexes, transactions and concurrency.",
    "Translate calculus to SQL, derive keys and decompositions, compute index fanout and test schedules for serializability.",
    "",
    "Lesson example",
    "https://www.youtube.com/watch?v=JM-U9WMkvLI",
  ),
  Course(
    "Computer Networks (Complete Playlist)",
    "Gate Smashers",
    107,
    17,
    17,
    "Networks · §10",
    "Limited",
    "A distance-vector lesson supports routing. Use graph algorithms and OS first. Verify the 2027 transport and application details separately.",
    "Layers, circuit/packet/virtual-circuit switching, performance, error detection, MAC, Ethernet, distance-vector and link-state routing, IPv4 fragmentation, CIDR, NAT, TCP flow and congestion, sockets, DNS and HTTP.",
    "Calculate delays and CRC, update routes, split IPv4 fragments, size CIDR blocks, trace NAT and TCP windows, order socket calls and count DNS/HTTP round trips.",
    "",
    "Lesson example",
    "https://www.youtube.com/watch?v=5ZuP5qjbKSI",
  ),
  Course(
    "C Programming",
    "Gate Smashers",
    48,
    8,
    18,
    "C fallback · §4",
    "Limited",
    "A recursion lesson is available. Use it for stack traces or switch here if Pankaj’s pace does not suit you.",
    "C recursion and stack behavior.",
    "Redo the failed C tracing set.",
    "",
    "Lesson example",
    "https://www.youtube.com/watch?v=azXr6nTaD9M",
  ),
  Course(
    "DBMS (Database Management system) Complete Playlist",
    "Gate Smashers",
    141,
    16,
    19,
    "DBMS fallback · §9",
    "Moderate",
    "The catalogue identifies ER, algebra and normalization. Use one targeted explanation when a database PYQ exposes a weakness.",
    "ER diagrams, algebra, keys and normalization.",
    "Repeat failed key and decomposition problems.",
    "",
    "Class Central · outline, 0 reviews",
    "https://www.classcentral.com/course/youtube-dbms-database-management-system-complete-playlist-46805",
  ),
  Course(
    "TOC(Theory of Computation)",
    "Gate Smashers",
    69,
    14,
    20,
    "TOC fallback · §6",
    "Moderate",
    "The outline names pumping and Turing machine examples. Pick a specific construction you missed.",
    "Automata, pumping and machine design.",
    "Retry the language classification or machine-construction set.",
    "",
    "Class Central · outline, 0 reviews",
    "https://www.classcentral.com/course/youtube-toc-theory-of-computation-46804",
  ),
  Course(
    "Computer Organization and Architecture (Complete Playlist)",
    "Gate Smashers",
    66,
    12,
    21,
    "Architecture fallback · §3",
    "Moderate",
    "The outline lists cache mapping examples. Prefer it for focused drills after Gothi.",
    "Addressing and cache mapping.",
    "Redo tag/index/offset and cache-hit questions.",
    "",
    "Class Central · outline, 0 reviews",
    "https://www.classcentral.com/course/youtube-computer-organization-and-architecture-complete-playlist-46809",
  ),
  Course(
    "Digital Logic (Complete Playlist)",
    "Gate Smashers",
    60,
    11,
    22,
    "Digital revision · §2",
    "Limited",
    "Based on your import only. Use for a second explanation, with no verified comparative rating.",
    "Boolean simplification or circuit recap if indexed.",
    "Retry the failed K-map or sequential design set.",
    "",
    "Import notes only",
    "",
  ),
  Course(
    "Graph Theory",
    "Gate Smashers",
    11,
    4,
    23,
    "Graph revision · §1",
    "Limited",
    "A basic graph lesson exists. Your title check did not establish matching or colouring. Do not infer omission.",
    "Graph vocabulary and connectivity recap.",
    "Retry components and graph-degree questions.",
    "",
    "Lesson example",
    "https://www.youtube.com/watch?v=5eKDQmTzX2A",
  ),
  Course(
    "Smash Gate 2027",
    "Gate Smashers",
    9,
    18,
    24,
    "Revision only",
    "Limited",
    "Your review identifies this as revision. Use after a timed paper, never as primary coverage.",
    "Use only segments that match your error log.",
    "Redo missed questions from a mixed paper without notes.",
    "",
    "Import notes only",
    "",
  ),
  Course(
    "Strivers A2Z-DSA Course | DSA Playlist | Placements",
    "Striver",
    null,
    10,
    25,
    "Optional practice · §§4–5",
    "Moderate",
    "The provider’s A2Z sheet supports coding practice. It is not a substitute for C semantics or timed GATE questions.",
    "Select only relevant data structure and algorithm exercises.",
    "Return to C traces, complexity and graph PYQs after one implementation drill.",
    "",
    "takeUforward · A2Z practice sheet",
    "https://takeuforward.org/prep-hub/strivers-a2z-dsa-sheet",
  ),
];
const gateSources = <String, String>{
  "IIT Madras · GATE 2027 CS syllabus":
      "https://gate2027.iitm.ac.in/static/doc/GATE2027_Syllabus/CS_GATE2027_Syllabus.pdf",
  "IIT Madras · papers and answer keys": "https://gate2027.iitm.ac.in/download",
  "GATE Overflow · past questions": "https://gateoverflow.in/previous-years",
  "GATE Overflow · one candidate’s 2025 resource list":
      "https://gateoverflow.in/blog/16935/gate-cse-air-215-2025-strategy-mistakes-free-resources-rank",
};
String titleKey(String title) =>
    title.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
final _lookup = <String, Course>{
  for (final c in gateCourses) ...{
    titleKey(c.title): c,
    titleKey(c.provider + c.title): c,
    titleKey(c.title + c.provider): c,
    if (c.provider == 'Amit Khurana')
      titleKey(c.title.replaceAll('– Complete Playlist', '')): c,
  },
};
Course? courseFor(String title) => _lookup[titleKey(title)];
int compareCourses(Course? a, Course? b, ShelfOrder mode) {
  if (a == null || b == null) {
    return a == b
        ? 0
        : a == null
        ? 1
        : -1;
  }
  if (mode == ShelfOrder.published) {
    final order = b.rating.compareTo(a.rating);
    if (order != 0) return order;
  }
  if (mode == ShelfOrder.basic || mode == ShelfOrder.published) {
    final stage = (a.primary ? a.step : 18).compareTo(b.primary ? b.step : 18);
    if (stage != 0) return stage;
  }
  return a.rank.compareTo(b.rank);
}

List<Playlist> sortShelf(List<Playlist> input, ShelfOrder mode) {
  if (mode == ShelfOrder.imported) return input.toList();
  final orig = {for (int i = 0; i < input.length; i++) input[i].id: i};
  final byId = {for (final p in input) p.id: courseFor(p.title)};
  return input.toList()..sort((a, b) {
    final x = a.total - a.done, y = b.total - b.done;
    final v = switch (mode) {
      ShelfOrder.completed => b.done.compareTo(a.done),
      ShelfOrder.fewDone => a.done.compareTo(b.done),
      ShelfOrder.remaining => y.compareTo(x),
      ShelfOrder.fewLeft => x.compareTo(y),
      ShelfOrder.ratio => fraction(
        b.done,
        b.total,
      ).compareTo(fraction(a.done, a.total)),
      _ => compareCourses(byId[a.id], byId[b.id], mode),
    };
    if (v != 0) return v;
    final tie = compareCourses(byId[a.id], byId[b.id], ShelfOrder.basic);
    return tie != 0 ? tie : orig[a.id]!.compareTo(orig[b.id]!);
  });
}
