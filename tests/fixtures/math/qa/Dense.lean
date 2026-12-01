/-!
Dense formulas.
L0: $\sqrt{x_0 + y^0}$ ; $\int_0^{1} x^{1}\,dx$ ; $\int_0^{2} x^{2}\,dx$ ; $\sqrt{x_3 + y^3}$ ; $\sum_{i=4}^{4} i^2$ ; $\int_0^{5} x^{5}\,dx$.
L1: $\alpha_1 \le \beta^{1}$ ; $\binom{n}{2} + 2$ ; $\int_0^{3} x^{3}\,dx$ ; $\frac{a_4}{b^{4}}$ ; $\int_0^{5} x^{5}\,dx$ ; $\frac{a_6}{b^{6}}$.
L2: $\alpha_2 \le \beta^{2}$ ; $\sum_{i=3}^{3} i^2$ ; $\int_0^{4} x^{4}\,dx$ ; $\sqrt{x_5 + y^5}$ ; $\sqrt{x_6 + y^6}$ ; $\binom{n}{7} + 7$.
L3: $\alpha_3 \le \beta^{3}$ ; $\int_0^{4} x^{4}\,dx$ ; $\int_0^{5} x^{5}\,dx$ ; $\alpha_6 \le \beta^{6}$ ; $\alpha_7 \le \beta^{7}$ ; $\binom{n}{8} + 8$.
L4: $\sqrt{x_4 + y^4}$ ; $\sqrt{x_5 + y^5}$ ; $\binom{n}{6} + 6$ ; $\sqrt{x_7 + y^7}$ ; $\int_0^{8} x^{8}\,dx$ ; $\alpha_9 \le \beta^{9}$.
L5: $\binom{n}{5} + 5$ ; $\frac{a_6}{b^{6}}$ ; $\binom{n}{7} + 7$ ; $\frac{a_8}{b^{8}}$ ; $\sqrt{x_9 + y^9}$ ; $\int_0^{10} x^{10}\,dx$.
L6: $\frac{a_6}{b^{6}}$ ; $\sum_{i=7}^{7} i^2$ ; $\frac{a_8}{b^{8}}$ ; $\sum_{i=9}^{9} i^2$ ; $\alpha_10 \le \beta^{10}$ ; $\int_0^{11} x^{11}\,dx$.
L7: $\binom{n}{7} + 7$ ; $\alpha_8 \le \beta^{8}$ ; $\binom{n}{9} + 9$ ; $\alpha_10 \le \beta^{10}$ ; $\alpha_11 \le \beta^{11}$ ; $\binom{n}{12} + 12$.
L8: $\int_0^{8} x^{8}\,dx$ ; $\alpha_9 \le \beta^{9}$ ; $\sqrt{x_10 + y^10}$ ; $\sum_{i=11}^{11} i^2$ ; $\frac{a_12}{b^{12}}$ ; $\frac{a_13}{b^{0}}$.
L9: $\sqrt{x_9 + y^9}$ ; $\alpha_10 \le \beta^{10}$ ; $\sqrt{x_11 + y^11}$ ; $\sum_{i=12}^{12} i^2$ ; $\binom{n}{13} + 0$ ; $\alpha_14 \le \beta^{1}$.
L10: $\binom{n}{10} + 10$ ; $\sum_{i=11}^{11} i^2$ ; $\alpha_12 \le \beta^{12}$ ; $\int_0^{13} x^{0}\,dx$ ; $\alpha_14 \le \beta^{1}$ ; $\int_0^{15} x^{2}\,dx$.
L11: $\sum_{i=11}^{11} i^2$ ; $\int_0^{12} x^{12}\,dx$ ; $\int_0^{13} x^{0}\,dx$ ; $\alpha_14 \le \beta^{1}$ ; $\int_0^{15} x^{2}\,dx$ ; $\sqrt{x_16 + y^3}$.
L12: $\sum_{i=12}^{12} i^2$ ; $\binom{n}{13} + 0$ ; $\frac{a_14}{b^{1}}$ ; $\sum_{i=15}^{2} i^2$ ; $\int_0^{16} x^{3}\,dx$ ; $\binom{n}{17} + 4$.
L13: $\binom{n}{13} + 0$ ; $\sqrt{x_14 + y^1}$ ; $\binom{n}{15} + 2$ ; $\sum_{i=16}^{3} i^2$ ; $\int_0^{17} x^{4}\,dx$ ; $\int_0^{18} x^{5}\,dx$.
L14: $\int_0^{14} x^{1}\,dx$ ; $\frac{a_15}{b^{2}}$ ; $\binom{n}{16} + 3$ ; $\binom{n}{17} + 4$ ; $\sqrt{x_18 + y^5}$ ; $\binom{n}{19} + 6$.
L15: $\int_0^{15} x^{2}\,dx$ ; $\sum_{i=16}^{3} i^2$ ; $\sum_{i=17}^{4} i^2$ ; $\frac{a_18}{b^{5}}$ ; $\frac{a_19}{b^{6}}$ ; $\alpha_20 \le \beta^{7}$.
L16: $\binom{n}{16} + 3$ ; $\alpha_17 \le \beta^{4}$ ; $\frac{a_18}{b^{5}}$ ; $\sum_{i=19}^{6} i^2$ ; $\frac{a_20}{b^{7}}$ ; $\alpha_21 \le \beta^{8}$.
L17: $\sqrt{x_17 + y^4}$ ; $\frac{a_18}{b^{5}}$ ; $\sum_{i=19}^{6} i^2$ ; $\alpha_20 \le \beta^{7}$ ; $\alpha_21 \le \beta^{8}$ ; $\frac{a_22}{b^{9}}$.
L18: $\frac{a_18}{b^{5}}$ ; $\int_0^{19} x^{6}\,dx$ ; $\int_0^{20} x^{7}\,dx$ ; $\frac{a_21}{b^{8}}$ ; $\alpha_22 \le \beta^{9}$ ; $\binom{n}{23} + 10$.
L19: $\int_0^{19} x^{6}\,dx$ ; $\sum_{i=20}^{7} i^2$ ; $\int_0^{21} x^{8}\,dx$ ; $\sum_{i=22}^{9} i^2$ ; $\int_0^{23} x^{10}\,dx$ ; $\sqrt{x_24 + y^11}$.
L20: $\frac{a_20}{b^{7}}$ ; $\sum_{i=21}^{8} i^2$ ; $\frac{a_22}{b^{9}}$ ; $\frac{a_23}{b^{10}}$ ; $\frac{a_24}{b^{11}}$ ; $\int_0^{25} x^{12}\,dx$.
L21: $\int_0^{21} x^{8}\,dx$ ; $\frac{a_22}{b^{9}}$ ; $\sqrt{x_23 + y^10}$ ; $\alpha_24 \le \beta^{11}$ ; $\sum_{i=25}^{12} i^2$ ; $\int_0^{26} x^{0}\,dx$.
L22: $\sum_{i=22}^{9} i^2$ ; $\sqrt{x_23 + y^10}$ ; $\binom{n}{24} + 11$ ; $\frac{a_25}{b^{12}}$ ; $\sum_{i=26}^{0} i^2$ ; $\sum_{i=27}^{1} i^2$.
L23: $\sum_{i=23}^{10} i^2$ ; $\sqrt{x_24 + y^11}$ ; $\alpha_25 \le \beta^{12}$ ; $\alpha_26 \le \beta^{0}$ ; $\alpha_27 \le \beta^{1}$ ; $\int_0^{28} x^{2}\,dx$.
L24: $\alpha_24 \le \beta^{11}$ ; $\binom{n}{25} + 12$ ; $\int_0^{26} x^{0}\,dx$ ; $\binom{n}{27} + 1$ ; $\int_0^{28} x^{2}\,dx$ ; $\frac{a_29}{b^{3}}$.
L25: $\int_0^{25} x^{12}\,dx$ ; $\int_0^{26} x^{0}\,dx$ ; $\sum_{i=27}^{1} i^2$ ; $\alpha_28 \le \beta^{2}$ ; $\binom{n}{29} + 3$ ; $\binom{n}{30} + 4$.
L26: $\binom{n}{26} + 0$ ; $\sqrt{x_27 + y^1}$ ; $\sum_{i=28}^{2} i^2$ ; $\alpha_29 \le \beta^{3}$ ; $\sum_{i=30}^{4} i^2$ ; $\int_0^{31} x^{5}\,dx$.
L27: $\sum_{i=27}^{1} i^2$ ; $\int_0^{28} x^{2}\,dx$ ; $\sum_{i=29}^{3} i^2$ ; $\frac{a_30}{b^{4}}$ ; $\alpha_31 \le \beta^{5}$ ; $\int_0^{32} x^{6}\,dx$.
L28: $\sum_{i=28}^{2} i^2$ ; $\frac{a_29}{b^{3}}$ ; $\alpha_30 \le \beta^{4}$ ; $\int_0^{31} x^{5}\,dx$ ; $\int_0^{32} x^{6}\,dx$ ; $\binom{n}{33} + 7$.
L29: $\sqrt{x_29 + y^3}$ ; $\frac{a_30}{b^{4}}$ ; $\binom{n}{31} + 5$ ; $\binom{n}{32} + 6$ ; $\sum_{i=33}^{7} i^2$ ; $\alpha_34 \le \beta^{8}$.
L30: $\sum_{i=30}^{4} i^2$ ; $\binom{n}{31} + 5$ ; $\sum_{i=32}^{6} i^2$ ; $\int_0^{33} x^{7}\,dx$ ; $\binom{n}{34} + 8$ ; $\sum_{i=35}^{9} i^2$.
L31: $\binom{n}{31} + 5$ ; $\alpha_32 \le \beta^{6}$ ; $\frac{a_33}{b^{7}}$ ; $\int_0^{34} x^{8}\,dx$ ; $\frac{a_35}{b^{9}}$ ; $\binom{n}{36} + 10$.
L32: $\frac{a_32}{b^{6}}$ ; $\sum_{i=33}^{7} i^2$ ; $\sum_{i=34}^{8} i^2$ ; $\binom{n}{35} + 9$ ; $\alpha_36 \le \beta^{10}$ ; $\sum_{i=37}^{11} i^2$.
L33: $\int_0^{33} x^{7}\,dx$ ; $\int_0^{34} x^{8}\,dx$ ; $\sum_{i=35}^{9} i^2$ ; $\sqrt{x_36 + y^10}$ ; $\sum_{i=37}^{11} i^2$ ; $\sqrt{x_38 + y^12}$.
L34: $\sum_{i=34}^{8} i^2$ ; $\sum_{i=35}^{9} i^2$ ; $\int_0^{36} x^{10}\,dx$ ; $\sum_{i=37}^{11} i^2$ ; $\sum_{i=38}^{12} i^2$ ; $\alpha_39 \le \beta^{0}$.
L35: $\frac{a_35}{b^{9}}$ ; $\frac{a_36}{b^{10}}$ ; $\int_0^{37} x^{11}\,dx$ ; $\binom{n}{38} + 12$ ; $\binom{n}{39} + 0$ ; $\sqrt{x_40 + y^1}$.
L36: $\sum_{i=36}^{10} i^2$ ; $\int_0^{37} x^{11}\,dx$ ; $\sqrt{x_38 + y^12}$ ; $\binom{n}{39} + 0$ ; $\sum_{i=40}^{1} i^2$ ; $\sqrt{x_41 + y^2}$.
L37: $\sum_{i=37}^{11} i^2$ ; $\sqrt{x_38 + y^12}$ ; $\binom{n}{39} + 0$ ; $\alpha_40 \le \beta^{1}$ ; $\binom{n}{41} + 2$ ; $\binom{n}{42} + 3$.
L38: $\frac{a_38}{b^{12}}$ ; $\frac{a_39}{b^{0}}$ ; $\int_0^{40} x^{1}\,dx$ ; $\sum_{i=41}^{2} i^2$ ; $\sum_{i=42}^{3} i^2$ ; $\binom{n}{43} + 4$.
L39: $\sqrt{x_39 + y^0}$ ; $\alpha_40 \le \beta^{1}$ ; $\sqrt{x_41 + y^2}$ ; $\frac{a_42}{b^{3}}$ ; $\sum_{i=43}^{4} i^2$ ; $\binom{n}{44} + 5$.
L40: $\binom{n}{40} + 1$ ; $\sqrt{x_41 + y^2}$ ; $\int_0^{42} x^{3}\,dx$ ; $\alpha_43 \le \beta^{4}$ ; $\sum_{i=44}^{5} i^2$ ; $\sqrt{x_45 + y^6}$.
L41: $\frac{a_41}{b^{2}}$ ; $\frac{a_42}{b^{3}}$ ; $\int_0^{43} x^{4}\,dx$ ; $\sqrt{x_44 + y^5}$ ; $\sum_{i=45}^{6} i^2$ ; $\int_0^{46} x^{7}\,dx$.
L42: $\sqrt{x_42 + y^3}$ ; $\sum_{i=43}^{4} i^2$ ; $\sum_{i=44}^{5} i^2$ ; $\binom{n}{45} + 6$ ; $\frac{a_46}{b^{7}}$ ; $\int_0^{47} x^{8}\,dx$.
L43: $\sum_{i=43}^{4} i^2$ ; $\int_0^{44} x^{5}\,dx$ ; $\sqrt{x_45 + y^6}$ ; $\alpha_46 \le \beta^{7}$ ; $\sum_{i=47}^{8} i^2$ ; $\int_0^{48} x^{9}\,dx$.
L44: $\sum_{i=44}^{5} i^2$ ; $\alpha_45 \le \beta^{6}$ ; $\sum_{i=46}^{7} i^2$ ; $\binom{n}{47} + 8$ ; $\alpha_48 \le \beta^{9}$ ; $\sum_{i=49}^{10} i^2$.
L45: $\alpha_45 \le \beta^{6}$ ; $\int_0^{46} x^{7}\,dx$ ; $\alpha_47 \le \beta^{8}$ ; $\frac{a_48}{b^{9}}$ ; $\alpha_49 \le \beta^{10}$ ; $\sqrt{x_50 + y^11}$.
L46: $\sqrt{x_46 + y^7}$ ; $\frac{a_47}{b^{8}}$ ; $\alpha_48 \le \beta^{9}$ ; $\int_0^{49} x^{10}\,dx$ ; $\int_0^{50} x^{11}\,dx$ ; $\alpha_51 \le \beta^{12}$.
L47: $\int_0^{47} x^{8}\,dx$ ; $\binom{n}{48} + 9$ ; $\sqrt{x_49 + y^10}$ ; $\frac{a_50}{b^{11}}$ ; $\binom{n}{51} + 12$ ; $\alpha_52 \le \beta^{0}$.
L48: $\binom{n}{48} + 9$ ; $\binom{n}{49} + 10$ ; $\int_0^{50} x^{11}\,dx$ ; $\sum_{i=51}^{12} i^2$ ; $\int_0^{52} x^{0}\,dx$ ; $\sum_{i=53}^{1} i^2$.
L49: $\sqrt{x_49 + y^10}$ ; $\frac{a_50}{b^{11}}$ ; $\int_0^{51} x^{12}\,dx$ ; $\sum_{i=52}^{0} i^2$ ; $\frac{a_53}{b^{1}}$ ; $\sqrt{x_54 + y^2}$.
L50: $\frac{a_50}{b^{11}}$ ; $\frac{a_51}{b^{12}}$ ; $\binom{n}{52} + 0$ ; $\int_0^{53} x^{1}\,dx$ ; $\sqrt{x_54 + y^2}$ ; $\alpha_55 \le \beta^{3}$.
L51: $\int_0^{51} x^{12}\,dx$ ; $\frac{a_52}{b^{0}}$ ; $\frac{a_53}{b^{1}}$ ; $\alpha_54 \le \beta^{2}$ ; $\binom{n}{55} + 3$ ; $\frac{a_56}{b^{4}}$.
L52: $\sqrt{x_52 + y^0}$ ; $\int_0^{53} x^{1}\,dx$ ; $\sum_{i=54}^{2} i^2$ ; $\sqrt{x_55 + y^3}$ ; $\binom{n}{56} + 4$ ; $\frac{a_57}{b^{5}}$.
L53: $\int_0^{53} x^{1}\,dx$ ; $\int_0^{54} x^{2}\,dx$ ; $\alpha_55 \le \beta^{3}$ ; $\frac{a_56}{b^{4}}$ ; $\int_0^{57} x^{5}\,dx$ ; $\frac{a_58}{b^{6}}$.
L54: $\sum_{i=54}^{2} i^2$ ; $\sqrt{x_55 + y^3}$ ; $\sum_{i=56}^{4} i^2$ ; $\int_0^{57} x^{5}\,dx$ ; $\alpha_58 \le \beta^{6}$ ; $\frac{a_59}{b^{7}}$.
L55: $\sum_{i=55}^{3} i^2$ ; $\sqrt{x_56 + y^4}$ ; $\sqrt{x_57 + y^5}$ ; $\frac{a_58}{b^{6}}$ ; $\int_0^{59} x^{7}\,dx$ ; $\frac{a_60}{b^{8}}$.
L56: $\sqrt{x_56 + y^4}$ ; $\sqrt{x_57 + y^5}$ ; $\sum_{i=58}^{6} i^2$ ; $\sqrt{x_59 + y^7}$ ; $\frac{a_60}{b^{8}}$ ; $\alpha_61 \le \beta^{9}$.
L57: $\binom{n}{57} + 5$ ; $\int_0^{58} x^{6}\,dx$ ; $\alpha_59 \le \beta^{7}$ ; $\frac{a_60}{b^{8}}$ ; $\sum_{i=61}^{9} i^2$ ; $\sqrt{x_62 + y^10}$.
L58: $\sum_{i=58}^{6} i^2$ ; $\int_0^{59} x^{7}\,dx$ ; $\int_0^{60} x^{8}\,dx$ ; $\int_0^{61} x^{9}\,dx$ ; $\alpha_62 \le \beta^{10}$ ; $\frac{a_63}{b^{11}}$.
L59: $\alpha_59 \le \beta^{7}$ ; $\sum_{i=60}^{8} i^2$ ; $\frac{a_61}{b^{9}}$ ; $\frac{a_62}{b^{10}}$ ; $\sqrt{x_63 + y^11}$ ; $\frac{a_64}{b^{12}}$.
L60: $\frac{a_60}{b^{8}}$ ; $\frac{a_61}{b^{9}}$ ; $\frac{a_62}{b^{10}}$ ; $\alpha_63 \le \beta^{11}$ ; $\frac{a_64}{b^{12}}$ ; $\binom{n}{65} + 0$.
L61: $\frac{a_61}{b^{9}}$ ; $\int_0^{62} x^{10}\,dx$ ; $\int_0^{63} x^{11}\,dx$ ; $\alpha_64 \le \beta^{12}$ ; $\sum_{i=65}^{0} i^2$ ; $\sqrt{x_66 + y^1}$.
L62: $\sum_{i=62}^{10} i^2$ ; $\frac{a_63}{b^{11}}$ ; $\sum_{i=64}^{12} i^2$ ; $\alpha_65 \le \beta^{0}$ ; $\binom{n}{66} + 1$ ; $\alpha_67 \le \beta^{2}$.
L63: $\int_0^{63} x^{11}\,dx$ ; $\sum_{i=64}^{12} i^2$ ; $\sum_{i=65}^{0} i^2$ ; $\sum_{i=66}^{1} i^2$ ; $\sqrt{x_67 + y^2}$ ; $\sum_{i=68}^{3} i^2$.
L64: $\alpha_64 \le \beta^{12}$ ; $\frac{a_65}{b^{0}}$ ; $\sqrt{x_66 + y^1}$ ; $\int_0^{67} x^{2}\,dx$ ; $\frac{a_68}{b^{3}}$ ; $\binom{n}{69} + 4$.
L65: $\binom{n}{65} + 0$ ; $\alpha_66 \le \beta^{1}$ ; $\frac{a_67}{b^{2}}$ ; $\int_0^{68} x^{3}\,dx$ ; $\sqrt{x_69 + y^4}$ ; $\frac{a_70}{b^{5}}$.
L66: $\sum_{i=66}^{1} i^2$ ; $\alpha_67 \le \beta^{2}$ ; $\int_0^{68} x^{3}\,dx$ ; $\binom{n}{69} + 4$ ; $\int_0^{70} x^{5}\,dx$ ; $\alpha_71 \le \beta^{6}$.
L67: $\binom{n}{67} + 2$ ; $\frac{a_68}{b^{3}}$ ; $\int_0^{69} x^{4}\,dx$ ; $\alpha_70 \le \beta^{5}$ ; $\frac{a_71}{b^{6}}$ ; $\sum_{i=72}^{7} i^2$.
L68: $\binom{n}{68} + 3$ ; $\alpha_69 \le \beta^{4}$ ; $\binom{n}{70} + 5$ ; $\sum_{i=71}^{6} i^2$ ; $\alpha_72 \le \beta^{7}$ ; $\binom{n}{73} + 8$.
L69: $\alpha_69 \le \beta^{4}$ ; $\alpha_70 \le \beta^{5}$ ; $\frac{a_71}{b^{6}}$ ; $\sqrt{x_72 + y^7}$ ; $\sqrt{x_73 + y^8}$ ; $\int_0^{74} x^{9}\,dx$.
L70: $\sum_{i=70}^{5} i^2$ ; $\binom{n}{71} + 6$ ; $\int_0^{72} x^{7}\,dx$ ; $\frac{a_73}{b^{8}}$ ; $\alpha_74 \le \beta^{9}$ ; $\sqrt{x_75 + y^10}$.
L71: $\alpha_71 \le \beta^{6}$ ; $\sqrt{x_72 + y^7}$ ; $\frac{a_73}{b^{8}}$ ; $\sum_{i=74}^{9} i^2$ ; $\sum_{i=75}^{10} i^2$ ; $\int_0^{76} x^{11}\,dx$.
L72: $\sum_{i=72}^{7} i^2$ ; $\frac{a_73}{b^{8}}$ ; $\alpha_74 \le \beta^{9}$ ; $\binom{n}{75} + 10$ ; $\frac{a_76}{b^{11}}$ ; $\binom{n}{77} + 12$.
L73: $\binom{n}{73} + 8$ ; $\int_0^{74} x^{9}\,dx$ ; $\alpha_75 \le \beta^{10}$ ; $\binom{n}{76} + 11$ ; $\frac{a_77}{b^{12}}$ ; $\binom{n}{78} + 0$.
L74: $\sum_{i=74}^{9} i^2$ ; $\int_0^{75} x^{10}\,dx$ ; $\int_0^{76} x^{11}\,dx$ ; $\frac{a_77}{b^{12}}$ ; $\int_0^{78} x^{0}\,dx$ ; $\binom{n}{79} + 1$.
L75: $\frac{a_75}{b^{10}}$ ; $\alpha_76 \le \beta^{11}$ ; $\sqrt{x_77 + y^12}$ ; $\sqrt{x_78 + y^0}$ ; $\alpha_79 \le \beta^{1}$ ; $\frac{a_80}{b^{2}}$.
L76: $\int_0^{76} x^{11}\,dx$ ; $\frac{a_77}{b^{12}}$ ; $\int_0^{78} x^{0}\,dx$ ; $\frac{a_79}{b^{1}}$ ; $\binom{n}{80} + 2$ ; $\alpha_81 \le \beta^{3}$.
L77: $\sqrt{x_77 + y^12}$ ; $\frac{a_78}{b^{0}}$ ; $\sum_{i=79}^{1} i^2$ ; $\frac{a_80}{b^{2}}$ ; $\frac{a_81}{b^{3}}$ ; $\frac{a_82}{b^{4}}$.
L78: $\binom{n}{78} + 0$ ; $\alpha_79 \le \beta^{1}$ ; $\binom{n}{80} + 2$ ; $\sum_{i=81}^{3} i^2$ ; $\int_0^{82} x^{4}\,dx$ ; $\sum_{i=83}^{5} i^2$.
L79: $\frac{a_79}{b^{1}}$ ; $\frac{a_80}{b^{2}}$ ; $\int_0^{81} x^{3}\,dx$ ; $\int_0^{82} x^{4}\,dx$ ; $\int_0^{83} x^{5}\,dx$ ; $\binom{n}{84} + 6$.
L80: $\sqrt{x_80 + y^2}$ ; $\frac{a_81}{b^{3}}$ ; $\int_0^{82} x^{4}\,dx$ ; $\binom{n}{83} + 5$ ; $\frac{a_84}{b^{6}}$ ; $\int_0^{85} x^{7}\,dx$.
L81: $\frac{a_81}{b^{3}}$ ; $\int_0^{82} x^{4}\,dx$ ; $\sum_{i=83}^{5} i^2$ ; $\int_0^{84} x^{6}\,dx$ ; $\sqrt{x_85 + y^7}$ ; $\frac{a_86}{b^{8}}$.
L82: $\sqrt{x_82 + y^4}$ ; $\sqrt{x_83 + y^5}$ ; $\binom{n}{84} + 6$ ; $\sqrt{x_85 + y^7}$ ; $\alpha_86 \le \beta^{8}$ ; $\int_0^{87} x^{9}\,dx$.
L83: $\binom{n}{83} + 5$ ; $\alpha_84 \le \beta^{6}$ ; $\sum_{i=85}^{7} i^2$ ; $\sum_{i=86}^{8} i^2$ ; $\int_0^{87} x^{9}\,dx$ ; $\alpha_88 \le \beta^{10}$.
L84: $\sum_{i=84}^{6} i^2$ ; $\int_0^{85} x^{7}\,dx$ ; $\alpha_86 \le \beta^{8}$ ; $\frac{a_87}{b^{9}}$ ; $\alpha_88 \le \beta^{10}$ ; $\int_0^{89} x^{11}\,dx$.
L85: $\sqrt{x_85 + y^7}$ ; $\alpha_86 \le \beta^{8}$ ; $\binom{n}{87} + 9$ ; $\sqrt{x_88 + y^10}$ ; $\alpha_89 \le \beta^{11}$ ; $\binom{n}{90} + 12$.
L86: $\int_0^{86} x^{8}\,dx$ ; $\int_0^{87} x^{9}\,dx$ ; $\binom{n}{88} + 10$ ; $\int_0^{89} x^{11}\,dx$ ; $\binom{n}{90} + 12$ ; $\alpha_91 \le \beta^{0}$.
L87: $\sqrt{x_87 + y^9}$ ; $\binom{n}{88} + 10$ ; $\alpha_89 \le \beta^{11}$ ; $\sqrt{x_90 + y^12}$ ; $\sqrt{x_91 + y^0}$ ; $\frac{a_92}{b^{1}}$.
L88: $\alpha_88 \le \beta^{10}$ ; $\binom{n}{89} + 11$ ; $\alpha_90 \le \beta^{12}$ ; $\binom{n}{91} + 0$ ; $\int_0^{92} x^{1}\,dx$ ; $\alpha_93 \le \beta^{2}$.
L89: $\int_0^{89} x^{11}\,dx$ ; $\binom{n}{90} + 12$ ; $\sqrt{x_91 + y^0}$ ; $\sqrt{x_92 + y^1}$ ; $\sum_{i=93}^{2} i^2$ ; $\sqrt{x_94 + y^3}$.
L90: $\sqrt{x_90 + y^12}$ ; $\int_0^{91} x^{0}\,dx$ ; $\int_0^{92} x^{1}\,dx$ ; $\sum_{i=93}^{2} i^2$ ; $\sqrt{x_94 + y^3}$ ; $\binom{n}{95} + 4$.
L91: $\int_0^{91} x^{0}\,dx$ ; $\sum_{i=92}^{1} i^2$ ; $\binom{n}{93} + 2$ ; $\binom{n}{94} + 3$ ; $\alpha_95 \le \beta^{4}$ ; $\int_0^{96} x^{5}\,dx$.
L92: $\int_0^{92} x^{1}\,dx$ ; $\int_0^{93} x^{2}\,dx$ ; $\sum_{i=94}^{3} i^2$ ; $\sqrt{x_95 + y^4}$ ; $\sum_{i=96}^{5} i^2$ ; $\frac{a_97}{b^{6}}$.
L93: $\sum_{i=93}^{2} i^2$ ; $\alpha_94 \le \beta^{3}$ ; $\alpha_95 \le \beta^{4}$ ; $\sqrt{x_96 + y^5}$ ; $\sqrt{x_97 + y^6}$ ; $\int_0^{98} x^{7}\,dx$.
L94: $\sum_{i=94}^{3} i^2$ ; $\sqrt{x_95 + y^4}$ ; $\sum_{i=96}^{5} i^2$ ; $\alpha_97 \le \beta^{6}$ ; $\sqrt{x_98 + y^7}$ ; $\alpha_99 \le \beta^{8}$.
L95: $\binom{n}{95} + 4$ ; $\alpha_96 \le \beta^{5}$ ; $\binom{n}{97} + 6$ ; $\int_0^{98} x^{7}\,dx$ ; $\sqrt{x_99 + y^8}$ ; $\alpha_100 \le \beta^{9}$.
L96: $\int_0^{96} x^{5}\,dx$ ; $\binom{n}{97} + 6$ ; $\int_0^{98} x^{7}\,dx$ ; $\frac{a_99}{b^{8}}$ ; $\alpha_100 \le \beta^{9}$ ; $\binom{n}{101} + 10$.
L97: $\frac{a_97}{b^{6}}$ ; $\alpha_98 \le \beta^{7}$ ; $\binom{n}{99} + 8$ ; $\frac{a_100}{b^{9}}$ ; $\alpha_101 \le \beta^{10}$ ; $\sqrt{x_102 + y^11}$.
L98: $\sqrt{x_98 + y^7}$ ; $\binom{n}{99} + 8$ ; $\binom{n}{100} + 9$ ; $\binom{n}{101} + 10$ ; $\frac{a_102}{b^{11}}$ ; $\sqrt{x_103 + y^12}$.
L99: $\sum_{i=99}^{8} i^2$ ; $\sqrt{x_100 + y^9}$ ; $\sqrt{x_101 + y^10}$ ; $\sum_{i=102}^{11} i^2$ ; $\sqrt{x_103 + y^12}$ ; $\sqrt{x_104 + y^0}$.
L100: $\int_0^{100} x^{9}\,dx$ ; $\binom{n}{101} + 10$ ; $\binom{n}{102} + 11$ ; $\frac{a_103}{b^{12}}$ ; $\sum_{i=104}^{0} i^2$ ; $\sqrt{x_105 + y^1}$.
L101: $\frac{a_101}{b^{10}}$ ; $\sum_{i=102}^{11} i^2$ ; $\sqrt{x_103 + y^12}$ ; $\alpha_104 \le \beta^{0}$ ; $\frac{a_105}{b^{1}}$ ; $\binom{n}{106} + 2$.
L102: $\frac{a_102}{b^{11}}$ ; $\frac{a_103}{b^{12}}$ ; $\frac{a_104}{b^{0}}$ ; $\sum_{i=105}^{1} i^2$ ; $\sum_{i=106}^{2} i^2$ ; $\frac{a_107}{b^{3}}$.
L103: $\sum_{i=103}^{12} i^2$ ; $\alpha_104 \le \beta^{0}$ ; $\int_0^{105} x^{1}\,dx$ ; $\binom{n}{106} + 2$ ; $\binom{n}{107} + 3$ ; $\sum_{i=108}^{4} i^2$.
L104: $\frac{a_104}{b^{0}}$ ; $\frac{a_105}{b^{1}}$ ; $\sum_{i=106}^{2} i^2$ ; $\sum_{i=107}^{3} i^2$ ; $\alpha_108 \le \beta^{4}$ ; $\alpha_109 \le \beta^{5}$.
L105: $\alpha_105 \le \beta^{1}$ ; $\frac{a_106}{b^{2}}$ ; $\sqrt{x_107 + y^3}$ ; $\binom{n}{108} + 4$ ; $\int_0^{109} x^{5}\,dx$ ; $\binom{n}{110} + 6$.
L106: $\alpha_106 \le \beta^{2}$ ; $\alpha_107 \le \beta^{3}$ ; $\sqrt{x_108 + y^4}$ ; $\int_0^{109} x^{5}\,dx$ ; $\sum_{i=110}^{6} i^2$ ; $\frac{a_111}{b^{7}}$.
L107: $\sum_{i=107}^{3} i^2$ ; $\frac{a_108}{b^{4}}$ ; $\binom{n}{109} + 5$ ; $\alpha_110 \le \beta^{6}$ ; $\frac{a_111}{b^{7}}$ ; $\alpha_112 \le \beta^{8}$.
L108: $\int_0^{108} x^{4}\,dx$ ; $\sum_{i=109}^{5} i^2$ ; $\frac{a_110}{b^{6}}$ ; $\int_0^{111} x^{7}\,dx$ ; $\binom{n}{112} + 8$ ; $\sum_{i=113}^{9} i^2$.
L109: $\binom{n}{109} + 5$ ; $\sum_{i=110}^{6} i^2$ ; $\alpha_111 \le \beta^{7}$ ; $\sum_{i=112}^{8} i^2$ ; $\binom{n}{113} + 9$ ; $\binom{n}{114} + 10$.
L110: $\binom{n}{110} + 6$ ; $\binom{n}{111} + 7$ ; $\sum_{i=112}^{8} i^2$ ; $\frac{a_113}{b^{9}}$ ; $\sum_{i=114}^{10} i^2$ ; $\binom{n}{115} + 11$.
L111: $\int_0^{111} x^{7}\,dx$ ; $\int_0^{112} x^{8}\,dx$ ; $\int_0^{113} x^{9}\,dx$ ; $\frac{a_114}{b^{10}}$ ; $\binom{n}{115} + 11$ ; $\alpha_116 \le \beta^{12}$.
L112: $\int_0^{112} x^{8}\,dx$ ; $\sum_{i=113}^{9} i^2$ ; $\frac{a_114}{b^{10}}$ ; $\binom{n}{115} + 11$ ; $\sum_{i=116}^{12} i^2$ ; $\binom{n}{117} + 0$.
L113: $\binom{n}{113} + 9$ ; $\int_0^{114} x^{10}\,dx$ ; $\binom{n}{115} + 11$ ; $\sqrt{x_116 + y^12}$ ; $\binom{n}{117} + 0$ ; $\binom{n}{118} + 1$.
L114: $\binom{n}{114} + 10$ ; $\binom{n}{115} + 11$ ; $\sqrt{x_116 + y^12}$ ; $\sqrt{x_117 + y^0}$ ; $\sum_{i=118}^{1} i^2$ ; $\binom{n}{119} + 2$.
L115: $\alpha_115 \le \beta^{11}$ ; $\frac{a_116}{b^{12}}$ ; $\frac{a_117}{b^{0}}$ ; $\int_0^{118} x^{1}\,dx$ ; $\sqrt{x_119 + y^2}$ ; $\sum_{i=120}^{3} i^2$.
L116: $\binom{n}{116} + 12$ ; $\binom{n}{117} + 0$ ; $\binom{n}{118} + 1$ ; $\int_0^{119} x^{2}\,dx$ ; $\alpha_120 \le \beta^{3}$ ; $\int_0^{121} x^{4}\,dx$.
L117: $\sum_{i=117}^{0} i^2$ ; $\binom{n}{118} + 1$ ; $\sqrt{x_119 + y^2}$ ; $\alpha_120 \le \beta^{3}$ ; $\alpha_121 \le \beta^{4}$ ; $\sum_{i=122}^{5} i^2$.
L118: $\sqrt{x_118 + y^1}$ ; $\binom{n}{119} + 2$ ; $\frac{a_120}{b^{3}}$ ; $\frac{a_121}{b^{4}}$ ; $\binom{n}{122} + 5$ ; $\sqrt{x_123 + y^6}$.
L119: $\int_0^{119} x^{2}\,dx$ ; $\int_0^{120} x^{3}\,dx$ ; $\int_0^{121} x^{4}\,dx$ ; $\binom{n}{122} + 5$ ; $\alpha_123 \le \beta^{6}$ ; $\sum_{i=124}^{7} i^2$.
L120: $\frac{a_120}{b^{3}}$ ; $\sum_{i=121}^{4} i^2$ ; $\sum_{i=122}^{5} i^2$ ; $\alpha_123 \le \beta^{6}$ ; $\frac{a_124}{b^{7}}$ ; $\sqrt{x_125 + y^8}$.
L121: $\frac{a_121}{b^{4}}$ ; $\alpha_122 \le \beta^{5}$ ; $\int_0^{123} x^{6}\,dx$ ; $\sum_{i=124}^{7} i^2$ ; $\sqrt{x_125 + y^8}$ ; $\binom{n}{126} + 9$.
L122: $\int_0^{122} x^{5}\,dx$ ; $\sum_{i=123}^{6} i^2$ ; $\sum_{i=124}^{7} i^2$ ; $\alpha_125 \le \beta^{8}$ ; $\alpha_126 \le \beta^{9}$ ; $\int_0^{127} x^{10}\,dx$.
L123: $\frac{a_123}{b^{6}}$ ; $\sum_{i=124}^{7} i^2$ ; $\alpha_125 \le \beta^{8}$ ; $\frac{a_126}{b^{9}}$ ; $\sqrt{x_127 + y^10}$ ; $\sum_{i=128}^{11} i^2$.
L124: $\int_0^{124} x^{7}\,dx$ ; $\frac{a_125}{b^{8}}$ ; $\binom{n}{126} + 9$ ; $\frac{a_127}{b^{10}}$ ; $\int_0^{128} x^{11}\,dx$ ; $\binom{n}{129} + 12$.
L125: $\frac{a_125}{b^{8}}$ ; $\sqrt{x_126 + y^9}$ ; $\binom{n}{127} + 10$ ; $\sqrt{x_128 + y^11}$ ; $\int_0^{129} x^{12}\,dx$ ; $\alpha_130 \le \beta^{0}$.
L126: $\binom{n}{126} + 9$ ; $\binom{n}{127} + 10$ ; $\alpha_128 \le \beta^{11}$ ; $\binom{n}{129} + 12$ ; $\sqrt{x_130 + y^0}$ ; $\int_0^{131} x^{1}\,dx$.
L127: $\int_0^{127} x^{10}\,dx$ ; $\sqrt{x_128 + y^11}$ ; $\alpha_129 \le \beta^{12}$ ; $\sqrt{x_130 + y^0}$ ; $\int_0^{131} x^{1}\,dx$ ; $\int_0^{132} x^{2}\,dx$.
L128: $\sqrt{x_128 + y^11}$ ; $\int_0^{129} x^{12}\,dx$ ; $\sqrt{x_130 + y^0}$ ; $\sqrt{x_131 + y^1}$ ; $\sum_{i=132}^{2} i^2$ ; $\sum_{i=133}^{3} i^2$.
L129: $\sum_{i=129}^{12} i^2$ ; $\frac{a_130}{b^{0}}$ ; $\alpha_131 \le \beta^{1}$ ; $\alpha_132 \le \beta^{2}$ ; $\alpha_133 \le \beta^{3}$ ; $\sum_{i=134}^{4} i^2$.
-/
def dense := 1
