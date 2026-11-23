enum PlayerLanguage { english, romanian }

typedef QuestionText = ({String prompt, List<String> options});

class Question {
  const Question(this.english, this.romanian, this.correctOption);

  final QuestionText english;
  final QuestionText romanian;
  final int correctOption;

  QuestionText inLanguage(PlayerLanguage language) => switch (language) {
        PlayerLanguage.english => english,
        PlayerLanguage.romanian => romanian,
      };
}

// Keep entries in the same order across releases so phones can share IDs.
// Both languages use the same option order, so a tap needs only an index.
const questions = [
  Question(
    (
      prompt: 'Which planet is known as the Red Planet?',
      options: ['Venus', 'Mars', 'Jupiter', 'Mercury']
    ),
    (
      prompt: 'Care planetă este cunoscută drept Planeta Roșie?',
      options: ['Venus', 'Marte', 'Jupiter', 'Mercur']
    ),
    1,
  ),
  Question(
    (
      prompt: 'How many days are in a week?',
      options: ['Five', 'Six', 'Seven', 'Eight']
    ),
    (
      prompt: 'Câte zile are o săptămână?',
      options: ['Cinci', 'Șase', 'Șapte', 'Opt']
    ),
    2,
  ),
  Question(
    (
      prompt: 'What is the capital of Italy?',
      options: ['Rome', 'Milan', 'Venice', 'Naples']
    ),
    (
      prompt: 'Care este capitala Italiei?',
      options: ['Roma', 'Milano', 'Veneția', 'Napoli']
    ),
    0,
  ),
  Question(
    (
      prompt: 'How many sides does a triangle have?',
      options: ['Six', 'Four', 'Five', 'Three']
    ),
    (
      prompt: 'Câte laturi are un triunghi?',
      options: ['Șase', 'Patru', 'Cinci', 'Trei']
    ),
    3,
  ),
  Question(
    (
      prompt: 'Which animal makes honey?',
      options: ['Bee', 'Ant', 'Butterfly', 'Ladybug']
    ),
    (
      prompt: 'Ce insectă produce miere?',
      options: ['Albina', 'Furnica', 'Fluturele', 'Buburuza']
    ),
    0,
  ),
  Question(
    (
      prompt: 'Which ocean is the largest?',
      options: ['Atlantic', 'Indian', 'Arctic', 'Pacific']
    ),
    (
      prompt: 'Care este cel mai mare ocean?',
      options: ['Atlantic', 'Indian', 'Arctic', 'Pacific']
    ),
    3,
  ),
  Question(
    (
      prompt: 'What is frozen water called?',
      options: ['Fog', 'Ice', 'Steam', 'Rain']
    ),
    (
      prompt: 'Cum se numește apa înghețată?',
      options: ['Ceață', 'Gheață', 'Abur', 'Ploaie']
    ),
    1,
  ),
  Question(
    (
      prompt: 'Which country has the city of Paris?',
      options: ['Spain', 'Germany', 'France', 'Belgium']
    ),
    (
      prompt: 'În ce țară se află orașul Paris?',
      options: ['Spania', 'Germania', 'Franța', 'Belgia']
    ),
    2,
  ),
  Question(
    (
      prompt: 'How many legs does a spider have?',
      options: ['Six', 'Eight', 'Ten', 'Twelve']
    ),
    (
      prompt: 'Câte picioare are un păianjen?',
      options: ['Șase', 'Opt', 'Zece', 'Douăsprezece']
    ),
    1,
  ),
  Question(
    (
      prompt: 'What do we call a baby dog?',
      options: ['Calf', 'Kitten', 'Puppy', 'Chick']
    ),
    (
      prompt: 'Cum se numește puiul de câine?',
      options: ['Vițel', 'Pisoi', 'Cățel', 'Pui de găină']
    ),
    2,
  ),
  Question(
    (
      prompt: 'Which month comes after April?',
      options: ['May', 'June', 'March', 'July']
    ),
    (
      prompt: 'Ce lună urmează după aprilie?',
      options: ['Mai', 'Iunie', 'Martie', 'Iulie']
    ),
    0,
  ),
  Question(
    (
      prompt: 'Which shape has no corners?',
      options: ['Square', 'Triangle', 'Circle', 'Rectangle']
    ),
    (
      prompt: 'Care figură nu are colțuri?',
      options: ['Pătrat', 'Triunghi', 'Cerc', 'Dreptunghi']
    ),
    2,
  ),
  Question(
    (
      prompt: 'Which instrument has black and white keys?',
      options: ['Violin', 'Trumpet', 'Drum', 'Piano']
    ),
    (
      prompt: 'Ce instrument are clape albe și negre?',
      options: ['Vioară', 'Trompetă', 'Tobă', 'Pian']
    ),
    3,
  ),
  Question(
    (
      prompt: 'Which fruit grows in bunches on a vine?',
      options: ['Apples', 'Pears', 'Grapes', 'Peaches']
    ),
    (
      prompt: 'Ce fructe cresc în ciorchini pe vița-de-vie?',
      options: ['Mere', 'Pere', 'Struguri', 'Piersici']
    ),
    2,
  ),
  Question(
    (
      prompt: 'What is the capital of Romania?',
      options: ['Bucharest', 'Brașov', 'Iași', 'Timișoara']
    ),
    (
      prompt: 'Care este capitala României?',
      options: ['București', 'Brașov', 'Iași', 'Timișoara']
    ),
    0,
  ),
  Question(
    (
      prompt: 'Which sport uses a net and a shuttlecock?',
      options: ['Basketball', 'Handball', 'Volleyball', 'Badminton']
    ),
    (
      prompt: 'Ce sport se joacă cu fileu și fluturaș?',
      options: ['Baschet', 'Handbal', 'Volei', 'Badminton']
    ),
    3,
  ),
  Question(
    (
      prompt: 'Which sense do you use to hear music?',
      options: ['Sight', 'Hearing', 'Smell', 'Taste']
    ),
    (
      prompt: 'Ce simț folosești când asculți muzică?',
      options: ['Văzul', 'Auzul', 'Mirosul', 'Gustul']
    ),
    1,
  ),
  Question(
    (
      prompt: 'How many minutes are in an hour?',
      options: ['Thirty', 'Forty', 'Sixty', 'One hundred']
    ),
    (
      prompt: 'Câte minute are o oră?',
      options: ['Treizeci', 'Patruzeci', 'Șaizeci', 'O sută']
    ),
    2,
  ),
  Question(
    (
      prompt: 'Which animal has a trunk?',
      options: ['Elephant', 'Lion', 'Zebra', 'Giraffe']
    ),
    (
      prompt: 'Ce animal are trompă?',
      options: ['Elefantul', 'Leul', 'Zebra', 'Girafa']
    ),
    0,
  ),
  Question(
    (
      prompt: 'Which star is closest to Earth?',
      options: ['Sirius', 'Polaris', 'Vega', 'The Sun']
    ),
    (
      prompt: 'Care stea este cea mai apropiată de Pământ?',
      options: ['Sirius', 'Steaua Polară', 'Vega', 'Soarele']
    ),
    3,
  ),
];
