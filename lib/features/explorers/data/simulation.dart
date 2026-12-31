import 'dart:math' as math;

import 'glb_model.dart';

class SceneLabel {
  final String title;
  final String description;
  final String? part;
  final List<double>? position;

  const SceneLabel(this.title, this.description, {this.part, this.position});

  List<double>? locate(GlbModel model) {
    if (position != null) {
      return model.fromBlender(position![0], position![1], position![2]);
    }
    if (part != null) {
      final p = model.parts[part!];
      if (p == null) return null;
      final c = p.center;
      // Place the marker toward the front of the part.
      return [c[0], c[1], c[2] + (p.hi[2] - p.lo[2]) * 0.25];
    }
    return null;
  }
}

enum SceneEffect {
  none,
  space,
  solar,
  body,
  heart,
  lungs,
  brain,
  digestion,
  savanna,
  forest,
  reef,
  water,
  volcano,
  factory,
  energy,
  landmark,
  climate,
  flag,
}

class SceneSimulation {
  final SceneEffect effect;
  final String title;
  final List<SceneLabel> labels;
  const SceneSimulation(this.effect, this.title, this.labels);
}

SceneLabel _at(
  String title,
  String description,
  double x,
  double y,
  double z,
) => SceneLabel(title, description, position: [x, y, z]);

SceneLabel _part(String part, String title, String description) =>
    SceneLabel(title, description, part: part);

SceneSimulation simulationFor(String model) {
  switch (model) {
    case 'solar_system':
      return SceneSimulation(SceneEffect.solar, 'Planets orbiting the Sun', [
        _part('Sun', 'Sun', 'The Sun’s gravity keeps the planets in orbit.'),
        _part(
          'Mercury',
          'Mercury',
          'The closest planet to the Sun completes the shortest orbit.',
        ),
        _part('Venus', 'Venus', 'Venus is the second planet from the Sun.'),
        _part(
          'Earth',
          'Earth',
          'Earth travels around the Sun once every 365.25 days.',
        ),
        _part(
          'Mars',
          'Mars',
          'Mars takes about 687 Earth days to orbit the Sun.',
        ),
        _part(
          'Jupiter',
          'Jupiter',
          'Jupiter is the largest planet and takes about 12 years to orbit.',
        ),
        _part(
          'Saturn',
          'Saturn',
          'Saturn’s rings are made mostly of ice and rock.',
        ),
        _part(
          'Uranus',
          'Uranus',
          'Uranus rotates on its side as it orbits the Sun.',
        ),
        _part(
          'Neptune',
          'Neptune',
          'Neptune is the most distant planet and moves most slowly.',
        ),
      ]);
    case 'earth':
      return SceneSimulation(SceneEffect.space, 'Earth rotating on its axis', [
        _at(
          'North Pole',
          'Earth rotates around an axis that passes through the poles.',
          0,
          0,
          1,
        ),
        _at(
          'Africa',
          'Africa is crossed by both the Equator and the Prime Meridian.',
          .97,
          .24,
          .1,
        ),
        _at(
          'South America',
          'South America lies mostly in the Southern and Western Hemispheres.',
          .45,
          -.78,
          -.26,
        ),
        _at(
          'North America',
          'North America extends from the Arctic toward the tropics.',
          .05,
          -.76,
          .64,
        ),
        _at('Asia', 'Asia is the largest continent.', 0, .77, .64),
      ]);
    case 'moon':
    case 'titan':
    case 'europa':
      return SceneSimulation(SceneEffect.space, 'Rotating moon', [
        _at(
          'Surface',
          'The surface records impacts, ice or other changes over time.',
          0,
          -1,
          .1,
        ),
        _at('North Pole', 'The moon rotates around its axis.', 0, 0, 1),
        _at(
          'Equator',
          'The equator divides the northern and southern hemispheres.',
          1,
          0,
          0,
        ),
      ]);
    case 'sun':
    case 'star':
      return SceneSimulation(SceneEffect.space, 'Radiating light and heat', [
        _at(
          'Surface',
          'The star releases light and heat produced by fusion in its core.',
          0,
          -1,
          0,
        ),
        _at(
          'Northern hemisphere',
          'Stars rotate, although different parts can rotate at different speeds.',
          0,
          0,
          1,
        ),
      ]);
    case 'galaxy':
      return SceneSimulation(SceneEffect.space, 'Rotating spiral galaxy', [
        _at(
          'Galactic centre',
          'Stars are packed densely around the centre of the galaxy.',
          0,
          0,
          .1,
        ),
        _at(
          'Spiral arm',
          'Spiral arms contain gas, dust and many newly forming stars.',
          1.1,
          .3,
          0,
        ),
        _at(
          'Outer disc',
          'The outer disc contains older and younger stars spread far apart.',
          -1.3,
          -.4,
          0,
        ),
      ]);
    case 'saturn':
      return SceneSimulation(SceneEffect.space, 'Saturn and its rings', [
        _part(
          'main',
          'Saturn',
          'Saturn rotates once in about ten and a half hours.',
        ),
        _at(
          'Rings',
          'Billions of ice and rock particles orbit the planet.',
          1.65,
          0,
          0,
        ),
      ]);
    case 'human_body':
      return SceneSimulation(SceneEffect.body, 'Body systems working together', [
        _part(
          'brain',
          'Brain',
          'The brain receives signals and controls movement and automatic functions.',
        ),
        _part(
          'lungs',
          'Lungs',
          'The lungs expand as you breathe in and contract as you breathe out.',
        ),
        _part(
          'heart',
          'Heart',
          'The heart contracts rhythmically to pump blood through the body.',
        ),
        _part(
          'liver',
          'Liver',
          'The liver processes nutrients and produces bile.',
        ),
        _part(
          'stomach',
          'Stomach',
          'Muscles in the stomach mix food with digestive juices.',
        ),
        _part(
          'intestines',
          'Intestines',
          'The intestines absorb nutrients and water.',
        ),
        _part(
          'kidneys',
          'Kidneys',
          'The kidneys filter blood and remove waste.',
        ),
        _at(
          'Femur',
          'The femur supports the weight of the body when standing and walking.',
          .17,
          -.06,
          -.3,
        ),
      ]);
    case 'skeleton':
      return SceneSimulation(SceneEffect.body, 'Exploring the skeleton', [
        _at('Skull', 'The skull protects the brain.', 0, -.22, 1.65),
        _at(
          'Rib cage',
          'The ribs protect the heart and lungs and move during breathing.',
          .25,
          -.12,
          1.1,
        ),
        _at(
          'Humerus',
          'The humerus is the bone of the upper arm.',
          .45,
          -.04,
          1.05,
        ),
        _at(
          'Pelvis',
          'The pelvis supports the upper body and connects it to the legs.',
          0,
          -.12,
          .08,
        ),
        _at(
          'Femur',
          'The femur is the longest bone in the human body.',
          .17,
          -.06,
          -.3,
        ),
        _at(
          'Tibia',
          'The tibia carries most of the weight in the lower leg.',
          .16,
          -.05,
          -.88,
        ),
      ]);
    case 'muscles':
      return SceneSimulation(SceneEffect.body, 'Muscles producing movement', [
        _at(
          'Pectoral muscles',
          'Chest muscles move the arms toward the centre of the body.',
          -.16,
          -.17,
          1.12,
        ),
        _at('Biceps', 'The biceps bends the elbow.', .47, -.1, 1),
        _at(
          'Abdominal muscles',
          'Abdominal muscles support the trunk and help it bend.',
          0,
          -.17,
          .75,
        ),
        _at(
          'Quadriceps',
          'The quadriceps straighten the knee.',
          .17,
          -.13,
          -.25,
        ),
        _at(
          'Calf',
          'Calf muscles help you stand on your toes and push off when walking.',
          .18,
          -.1,
          -.85,
        ),
      ]);
    case 'heart':
      return SceneSimulation(SceneEffect.heart, 'Heartbeat and blood flow', [
        _at(
          'Right side',
          'The right side of the heart pumps blood to the lungs.',
          -.2,
          -.2,
          .08,
        ),
        _at(
          'Left side',
          'The left side pumps oxygen-rich blood to the rest of the body.',
          .2,
          -.2,
          .08,
        ),
        _at(
          'Aorta',
          'The aorta carries blood away from the heart.',
          .1,
          -.02,
          .52,
        ),
        _at(
          'Apex',
          'The lower tip of the heart points toward the left.',
          .08,
          -.02,
          -.35,
        ),
      ]);
    case 'lungs':
      return SceneSimulation(SceneEffect.lungs, 'Breathing cycle', [
        _at(
          'Trachea',
          'Air travels through the trachea toward the lungs.',
          0,
          -.06,
          .5,
        ),
        _at('Right lung', 'The right lung has three lobes.', -.3, -.17, 0),
        _at(
          'Left lung',
          'The left lung has two lobes and leaves room for the heart.',
          .3,
          -.17,
          0,
        ),
      ]);
    case 'brain':
      return SceneSimulation(
        SceneEffect.brain,
        'Signals travelling through the brain',
        [
          _at(
            'Frontal region',
            'The front of the brain helps with planning, decisions and movement.',
            0,
            -.4,
            .05,
          ),
          _at(
            'Cerebrum',
            'The cerebrum processes senses, memory and conscious thought.',
            .25,
            0,
            .28,
          ),
          _at(
            'Cerebellum',
            'The cerebellum coordinates balance and movement.',
            0,
            .4,
            -.2,
          ),
          _at(
            'Brainstem',
            'The brainstem controls breathing and heart rate.',
            0,
            .12,
            -.4,
          ),
        ],
      );
    case 'stomach':
      return SceneSimulation(
        SceneEffect.digestion,
        'Food moving through digestion',
        [
          _at(
            'Esophagus',
            'The esophagus brings swallowed food into the stomach.',
            -.15,
            -.07,
            .5,
          ),
          _at(
            'Stomach',
            'The stomach churns food and mixes it with acid and enzymes.',
            .1,
            -.32,
            0,
          ),
          _at(
            'Pylorus',
            'The pylorus controls the passage of food into the small intestine.',
            -.45,
            -.03,
            -.02,
          ),
        ],
      );
    case 'savanna':
      return SceneSimulation(SceneEffect.savanna, 'Life on the savanna', [
        _at(
          'Elephant',
          'Elephants use their trunks to drink, eat and communicate.',
          -.35,
          -.5,
          .65,
        ),
        _at(
          'Giraffe',
          'Giraffes reach leaves high in the trees.',
          .75,
          -.45,
          1.1,
        ),
        _at(
          'Acacia tree',
          'Acacia trees provide food and shade for savanna animals.',
          -.9,
          .65,
          1,
        ),
        _at(
          'Waterhole',
          'Animals gather at waterholes, especially during the dry season.',
          .1,
          1.05,
          .04,
        ),
      ]);
    case 'rainforest':
      return SceneSimulation(SceneEffect.forest, 'Rainforest water cycle', [
        _at(
          'River',
          'The river carries water and nutrients through the forest.',
          .15,
          -1.1,
          .05,
        ),
        _at(
          'Canopy',
          'The canopy captures sunlight and shelters many animals.',
          -.65,
          .45,
          1.1,
        ),
        _at(
          'Bridge',
          'A bridge lets visitors cross the river without disturbing the water.',
          .15,
          -.1,
          .2,
        ),
        _at(
          'Forest floor',
          'Fallen leaves decompose and return nutrients to the soil.',
          .9,
          -.8,
          .03,
        ),
      ]);
    case 'museum':
      return SceneSimulation(SceneEffect.landmark, 'Visiting the museum', [
        _at(
          'Entrance',
          'Visitors enter here to begin exploring the exhibits.',
          0,
          -.4,
          .65,
        ),
        _at(
          'Columns',
          'Columns support the roof above the entrance.',
          -.6,
          -.52,
          .8,
        ),
        _at(
          'Roof',
          'The sloping roof directs rainwater away from the building.',
          0,
          -.5,
          1.7,
        ),
        _at('Steps', 'The steps lead up to the main entrance.', 0, -.8, .12),
      ]);
    case 'pyramids':
      return SceneSimulation(
        SceneEffect.landmark,
        'Sunlight across the pyramids',
        [
          _at(
            'Great Pyramid',
            'The largest pyramid was built as a royal tomb.',
            -.35,
            -.3,
            .8,
          ),
          _at(
            'Smaller pyramid',
            'Smaller pyramids stand beside the main monument.',
            .85,
            .2,
            .4,
          ),
          _at(
            'Sphinx',
            'The Sphinx is a monument with a lion’s body and a human head.',
            -.5,
            -.85,
            .25,
          ),
        ],
      );
    case 'chichen':
      return SceneSimulation(SceneEffect.landmark, 'Visiting Chichén Itzá', [
        _at(
          'Temple',
          'The temple stands at the top of the stepped pyramid.',
          0,
          -.32,
          1.27,
        ),
        _at('Staircase', 'Steep staircases lead to the temple.', 0, -.8, .5),
        _at(
          'Terraces',
          'Each terrace forms one level of the pyramid.',
          .7,
          -.7,
          .18,
        ),
      ]);
    case 'castle':
      return SceneSimulation(
        SceneEffect.landmark,
        'Exploring a medieval castle',
        [
          _at(
            'Gate',
            'The gate controlled who could enter the castle.',
            0,
            -.64,
            .3,
          ),
          _at(
            'Watchtower',
            'Guards watched the surrounding land from the towers.',
            -.85,
            -.65,
            1.3,
          ),
          _at(
            'Keep',
            'The keep was the strongest and safest part of the castle.',
            0,
            .1,
            1.6,
          ),
        ],
      );
    case 'factory':
      return SceneSimulation(SceneEffect.factory, 'Factory in operation', [
        _at(
          'Materials',
          'Raw materials and finished goods are stored in crates.',
          .8,
          -.4,
          .2,
        ),
        _at(
          'Production hall',
          'Machines inside the hall turn materials into products.',
          -.25,
          -.43,
          .5,
        ),
        _at(
          'Chimneys',
          'Chimneys release gases. Filters can reduce harmful emissions.',
          .85,
          .55,
          1.8,
        ),
      ]);
    case 'solar_farm':
      return SceneSimulation(
        SceneEffect.energy,
        'Generating renewable energy',
        [
          _at(
            'Solar panels',
            'Photovoltaic cells convert sunlight directly into electricity.',
            0,
            -.85,
            .45,
          ),
          _at(
            'Wind turbine',
            'Wind turns the blades, which drive a generator.',
            1.15,
            .88,
            1.65,
          ),
          _at(
            'Power collection',
            'Electricity from the panels is collected and sent to the grid.',
            -.9,
            .7,
            .45,
          ),
        ],
      );
    case 'reef':
      return SceneSimulation(SceneEffect.reef, 'Life beneath the ocean', [
        _at(
          'Coral',
          'Corals are colonies of small animals that build reefs.',
          0,
          0,
          .4,
        ),
        _at(
          'Fish',
          'Fish find food and shelter among the coral.',
          .43,
          -.25,
          1.03,
        ),
        _at('Seabed', 'Sand and broken shells cover the seabed.', -.6, -1, .02),
      ]);
    case 'mountains':
      return SceneSimulation(SceneEffect.water, 'Mountain weather and water', [
        _at(
          'Snowy summit',
          'Temperatures are lower at high elevations, so snow can remain here.',
          -.45,
          .35,
          1.75,
        ),
        _at(
          'Mountain slope',
          'Melting snow flows down the slopes into streams.',
          .65,
          .1,
          .6,
        ),
        _at(
          'Lake',
          'Water from the mountains collects in lakes.',
          .15,
          -.35,
          .05,
        ),
        _at('Forest', 'Trees grow on the warmer lower slopes.', -.65, -.9, .5),
      ]);
    case 'volcano':
      return SceneSimulation(SceneEffect.volcano, 'Volcanic eruption', [
        _at(
          'Crater',
          'Ash, gas and lava escape through the crater.',
          0,
          0,
          1.4,
        ),
        _at(
          'Lava flow',
          'Lava flows downhill and cools to form rock.',
          .02,
          -.9,
          .7,
        ),
        _at(
          'Ash cloud',
          'Fine ash can rise high into the atmosphere.',
          0,
          0,
          1.9,
        ),
        _at(
          'Fertile land',
          'Weathered volcanic rock creates fertile soil over time.',
          -1.1,
          -.8,
          .3,
        ),
      ]);
    case 'river':
      return SceneSimulation(SceneEffect.water, 'Water flowing downstream', [
        _at(
          'Source',
          'The river begins where rain and melting snow collect.',
          -.4,
          1.45,
          .1,
        ),
        _at(
          'Meander',
          'The river curves as it erodes and deposits sediment.',
          .1,
          -.1,
          .1,
        ),
        _at(
          'Bridge',
          'The bridge connects communities on opposite banks.',
          .08,
          -.1,
          .34,
        ),
        _at(
          'Village',
          'People settle near rivers to obtain water and grow crops.',
          .9,
          -.55,
          .35,
        ),
      ]);
    case 'climate':
      return SceneSimulation(SceneEffect.climate, 'Ecosystem simulation', [
        _at(
          'Forest',
          'Trees absorb carbon dioxide and provide habitats.',
          -.55,
          1.1,
          .8,
        ),
        _at(
          'Community',
          'People depend on clean water, healthy soil and stable weather.',
          -.25,
          -.85,
          .35,
        ),
        _at(
          'Emissions',
          'Burning fuels releases pollution and greenhouse gases.',
          .95,
          .65,
          1.25,
        ),
      ]);
    case 'pagoda':
      return SceneSimulation(SceneEffect.landmark, 'Spring at the pagoda', [
        _at(
          'Pagoda',
          'Traditional pagodas have several tiers and wide roofs.',
          0,
          -.5,
          1,
        ),
        _at(
          'Cherry blossoms',
          'Cherry trees blossom in spring and are celebrated during hanami.',
          -1.15,
          -.5,
          .8,
        ),
        _at('Spire', 'The spire rises from the top of the pagoda.', 0, 0, 1.9),
      ]);
    case 'hut':
      return SceneSimulation(SceneEffect.savanna, 'Traditional village', [
        _at(
          'Thatched roof',
          'Grass roofs provide shade and shed rainwater.',
          -.45,
          -.2,
          .9,
        ),
        _at(
          'Mud walls',
          'Thick earth walls help keep the interior cool.',
          .65,
          .02,
          .3,
        ),
        _at(
          'Gathering place',
          'Families and neighbours gather in the space between homes.',
          .15,
          -.75,
          .3,
        ),
      ]);
    case 'eiffel':
      return SceneSimulation(
        SceneEffect.landmark,
        'Visiting the Eiffel Tower',
        [
          _at('Base', 'Four iron legs support the tower.', -.65, -.65, .2),
          _at(
            'Observation level',
            'Visitors look across Paris from the tower’s platforms.',
            0,
            -.4,
            1.15,
          ),
          _at('Summit', 'The summit offers the highest view.', 0, 0, 2.05),
        ],
      );
    case 'taj':
      return SceneSimulation(SceneEffect.landmark, 'Visiting the Taj Mahal', [
        _at(
          'Central dome',
          'The white marble dome is the building’s most recognisable feature.',
          0,
          -.48,
          1.43,
        ),
        _at(
          'Minaret',
          'Four minarets stand at the corners of the platform.',
          -.98,
          -.7,
          1.3,
        ),
        _at(
          'Entrance',
          'The central arch leads into the mausoleum.',
          0,
          -.58,
          .52,
        ),
      ]);
    default:
      if (model.startsWith('flag_')) {
        return SceneSimulation(SceneEffect.flag, 'Flag waving in the wind', [
          _at(
            'Flag',
            'A national flag represents a country and its people.',
            .1,
            -.05,
            1.32,
          ),
          _at(
            'Flagpole',
            'The flag is attached to the pole so it can move in the wind.',
            -.85,
            0,
            .8,
          ),
        ]);
      }
      return SceneSimulation(SceneEffect.space, 'Planetary rotation', [
        _at('North Pole', 'The planet rotates around its axis.', 0, 0, 1),
        _at(
          'Equator',
          'The equator lies halfway between the two poles.',
          0,
          -1,
          0,
        ),
        _at(
          'Southern hemisphere',
          'The seasons in opposite hemispheres are reversed.',
          .5,
          -.5,
          -.65,
        ),
      ]);
  }
}

/// Deforms or moves a normalized vertex for the current simulation time.
void animateVertex(
  GlbModel model,
  SceneEffect effect,
  String part,
  double x,
  double y,
  double z,
  double time,
  List<double> out,
) {
  out[0] = x;
  out[1] = y;
  out[2] = z;
  if (time == 0) return;

  void scaleAround(double sx, double sy, double sz) {
    final p = model.parts[part];
    if (p == null) return;
    final c = _centerCache(model, part);
    out[0] = c[0] + (x - c[0]) * sx;
    out[1] = c[1] + (y - c[1]) * sy;
    out[2] = c[2] + (z - c[2]) * sz;
  }

  switch (effect) {
    case SceneEffect.solar:
      if (part == 'Sun' || part == 'orbits') return;
      const order = [
        'Mercury',
        'Venus',
        'Earth',
        'Mars',
        'Jupiter',
        'Saturn',
        'Uranus',
        'Neptune',
      ];
      final i = order.indexOf(part);
      if (i < 0) return;
      final angle = time * 1.1 / math.pow(i + 1, .75);
      final c = math.cos(angle), s = math.sin(angle);
      // The Sun is at the centre of the original solar system.
      final sun = _centerCache(model, 'Sun');
      final dx = x - sun[0], dz = z - sun[2];
      out[0] = sun[0] + c * dx + s * dz;
      out[2] = sun[2] - s * dx + c * dz;
    case SceneEffect.body:
      if (part == 'heart') {
        final beat = 1 + .12 * math.pow(math.max(0, math.sin(time * 6)), 3);
        scaleAround(beat, beat, beat);
      } else if (part == 'lungs') {
        final b = math.sin(time * 1.8);
        scaleAround(1 + .07 * b, 1 + .05 * b, 1 + .10 * b);
      } else if (part == 'stomach' || part == 'intestines') {
        final b = math.sin(time * 2.4);
        scaleAround(1 + .04 * b, 1 - .03 * b, 1 + .04 * b);
      }
    case SceneEffect.heart:
      final beat = 1 + .09 * math.pow(math.max(0, math.sin(time * 6)), 3);
      scaleAround(beat, beat, beat);
    case SceneEffect.lungs:
      final b = math.sin(time * 1.8);
      scaleAround(1 + .09 * b, 1 + .06 * b, 1 + .10 * b);
    case SceneEffect.digestion:
      final b = math.sin(time * 2.4 + y * 3);
      out[0] = x * (1 + .05 * b);
      out[2] = z * (1 - .04 * b);
    case SceneEffect.flag:
      if (x > -.65) {
        final p = model.toBlender(x, y, z);
        if (p[0] > -.78 && p[2] > .75) {
          final amount = (p[0] + .78) / 1.7;
          out[2] =
              z + math.sin(amount * 5 - time * 4) * .09 * amount * model.scale;
        }
      }
    case SceneEffect.forest:
    case SceneEffect.savanna:
    case SceneEffect.climate:
      if (part.startsWith('trees_')) {
        final p = model.toBlender(x, y, z);
        if (p[2] > .25) {
          out[0] =
              x + math.sin(time * 1.7 + p[0] * 2) * .018 * p[2] * model.scale;
        }
      }
    default:
      break;
  }
}

final _centers = Expando<Map<String, List<double>>>();

List<double> _centerCache(GlbModel model, String part) {
  final map = _centers[model] ??= {};
  return map.putIfAbsent(part, () => model.parts[part]?.center ?? [0, 0, 0]);
}
