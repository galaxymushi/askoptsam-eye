import 'eye_facts.dart';

/// Real, freely licensed photographs for the eye facts. Each file is a
/// downscaled crop (900 px wide) of the original on Wikimedia Commons, and the
/// author plus licence are shown under the picture in the fact screen.
///
/// The map is keyed by `EyeFact.id` on purpose: every fact shows a picture of
/// its own subject (a driver at night, a bright screen in a dark room, a blood
/// sugar test), not a generic picture shared with other facts.
class FactPhoto {
  const FactPhoto({
    required this.asset,
    required this.author,
    required this.license,
    required this.sourceUrl,
  });

  final String asset;
  final String author;
  final String license;
  final String sourceUrl;
}

const Map<String, FactPhoto> factPhotos = {
  'rule-20-20-20': FactPhoto(
    asset: 'assets/images/facts/rule-20-20-20.jpg',
    author: 'Tom Mrazek',
    license: 'CC BY 2.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Looking_into_the_Distance_(33017113901).jpg',
  ),
  'blinking': FactPhoto(
    asset: 'assets/images/facts/eye.jpg',
    author: 'Rapidreflex',
    license: 'CC BY-SA 4.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Human_eye_close_up,_anterior_view.jpg',
  ),
  'uv': FactPhoto(
    asset: 'assets/images/facts/sun.jpg',
    author: 'Vyacheslav Argenberg',
    license: 'CC BY 4.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Koh_Kut,_Thailand,_Sunglasses_2.jpg',
  ),
  'food': FactPhoto(
    asset: 'assets/images/facts/food.jpg',
    author: 'Ivykas',
    license: 'CC BY-SA 4.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Carrots_at_the_vegetable_market_place.jpg',
  ),
  'dry-eye': FactPhoto(
    asset: 'assets/images/facts/dry-eye.jpg',
    author: 'Jonathan Trobe, University of Michigan',
    license: 'CC BY 3.0',
    sourceUrl: 'https://commons.wikimedia.org/wiki/File:Dry_eyeKell.jpg',
  ),
  'checkup': FactPhoto(
    asset: 'assets/images/facts/checkup.jpg',
    author: 'Gkbediako',
    license: 'CC BY-SA 4.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:A_Ghanaian_Optometrist_performing_an_eye_examination_with_a_slit_lamp.jpg',
  ),
  'sleep': FactPhoto(
    asset: 'assets/images/facts/moon.jpg',
    author: 'Rachel Calamusa',
    license: 'CC BY-SA 2.0',
    sourceUrl: 'https://commons.wikimedia.org/wiki/File:Sleeping-girl.jpg',
  ),
  'smoke': FactPhoto(
    asset: 'assets/images/facts/smoke.jpg',
    author: 'Challiyil Eswaramangalath Vipin',
    license: 'CC BY-SA 2.0',
    sourceUrl: 'https://commons.wikimedia.org/wiki/File:Cigarette_smoke.jpg',
  ),
  'cataract': FactPhoto(
    asset: 'assets/images/facts/cataract.jpg',
    author: 'Rakesh Ahuja, MD',
    license: 'CC BY-SA 3.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Cataract_in_human_eye.png',
  ),
  'glaucoma': FactPhoto(
    asset: 'assets/images/facts/glaucoma.jpg',
    author: 'Jason7825 at English Wikipedia',
    license: 'CC BY-SA 3.0',
    sourceUrl: 'https://commons.wikimedia.org/wiki/File:Patient_and_tonometer.jpg',
  ),
  'diabetes': FactPhoto(
    asset: 'assets/images/facts/diabetes.jpg',
    author: 'Biswarup Ganguly',
    license: 'CC BY 3.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Blood_Glucose_Testing_-_Kolkata_2011-07-25_3975.jpg',
  ),
  'distance': FactPhoto(
    asset: 'assets/images/facts/distance.jpg',
    author: 'Shixart1985',
    license: 'CC BY 2.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Young_child_holding_smartphone_while_in_kitchen_with_adult_in_background_during_daytime_activities.jpg',
  ),
  'children': FactPhoto(
    asset: 'assets/images/facts/children.jpg',
    author: 'U.S. Fish and Wildlife Service',
    license: 'Public domain',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Children_playing_outdoors.jpg',
  ),
  'contacts': FactPhoto(
    asset: 'assets/images/facts/contacts.jpg',
    author: 'Reinhard MÃ¼ller',
    license: 'CC BY-SA 4.0',
    sourceUrl: 'https://commons.wikimedia.org/wiki/File:Eye_with_contact_lens.jpg',
  ),
  'hands': FactPhoto(
    asset: 'assets/images/facts/hands.jpg',
    author: 'Beat Ruest',
    license: 'CC BY-SA 4.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Washing_hands_with_soap_(1).jpg',
  ),
  'drops': FactPhoto(
    asset: 'assets/images/facts/drops.jpg',
    author: 'Destiny Deffo',
    license: 'CC BY-SA 4.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Application_de_La_goutte_ophtalmique_Pour_Les_Yeux_A_l%27h%C3%B4pital_Laquintinie_de_Douala_13.jpg',
  ),
  'brightness': FactPhoto(
    asset: 'assets/images/facts/brightness.jpg',
    author: 'Beercha',
    license: 'CC BY 2.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Woman_in_a_dark_room_looking_to_a_mac_computer.jpg',
  ),
  'headache': FactPhoto(
    asset: 'assets/images/facts/headache.jpg',
    author: 'Jose Navarro',
    license: 'CC BY 2.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Headache_touching_forehead.jpg',
  ),
  'night-driving': FactPhoto(
    asset: 'assets/images/facts/night-driving.jpg',
    author: 'Tom Reynolds',
    license: 'CC BY 2.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:DSC_0037_(1515385856).jpg',
  ),
  'vitamin-a': FactPhoto(
    asset: 'assets/images/facts/vitamin-a.jpg',
    author: 'George Chernilevsky',
    license: 'Public domain',
    sourceUrl: 'https://commons.wikimedia.org/wiki/File:Cucurbita_2011_G1.jpg',
  ),
  'presbyopia': FactPhoto(
    asset: 'assets/images/facts/presbyopia.jpg',
    author: 'State Library of Queensland',
    license: 'Public domain',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:StateLibQld_1_201763_Elderly_woman_reading_the_newspaper,_1930-1940.jpg',
  ),
  'spectacles': FactPhoto(
    asset: 'assets/images/facts/spectacles.jpg',
    author: 'Jacek Halicki',
    license: 'CC BY-SA 4.0',
    sourceUrl: 'https://commons.wikimedia.org/wiki/File:2023_Okulary_korekcyjne.jpg',
  ),
  'self-medication': FactPhoto(
    asset: 'assets/images/facts/self-medication.jpg',
    author: 'Lars Andreas',
    license: 'CC BY 2.0',
    sourceUrl: 'https://commons.wikimedia.org/wiki/File:Man_taking_eyedrops.jpg',
  ),
  'conjunctivitis': FactPhoto(
    asset: 'assets/images/facts/conjunctivitis.jpg',
    author: 'WaltFletcher',
    license: 'CC BY-SA 4.0',
    sourceUrl: 'https://commons.wikimedia.org/wiki/File:Bloodshot_Eyes.jpg',
  ),
  'swimming': FactPhoto(
    asset: 'assets/images/facts/swimming.jpg',
    author: 'Jpogi at Wikipedia',
    license: 'Public domain',
    sourceUrl: 'https://commons.wikimedia.org/wiki/File:Swimming_goggles.JPG',
  ),
  'safety-goggles': FactPhoto(
    asset: 'assets/images/facts/safety-goggles.jpg',
    author: 'Jacek Halicki',
    license: 'CC BY-SA 4.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:2023_Okulary_ochronne_(1).jpg',
  ),
  'reading-distance': FactPhoto(
    asset: 'assets/images/facts/reading-distance.jpg',
    author: 'Widad.sirkhotte',
    license: 'CC BY 4.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Close-up_of_child_reading_a_book.jpg',
  ),
  'school-vision': FactPhoto(
    asset: 'assets/images/facts/school-vision.jpg',
    author: 'Creative magnet',
    license: 'CC BY-SA 4.0',
    sourceUrl: 'https://commons.wikimedia.org/wiki/File:Snellen_Chart.jpg',
  ),
  'color-blindness': FactPhoto(
    asset: 'assets/images/facts/color-blindness.jpg',
    author: 'Wikimedia Commons contributor',
    license: 'CC BY 4.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Ishihara_colour_blindness_test,_London,_England,_1948_Wellcome_L0058975.jpg',
  ),
  'amblyopia': FactPhoto(
    asset: 'assets/images/facts/amblyopia.jpg',
    author: 'National Eye Institute, National Institutes of Health',
    license: 'Public domain',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Child_eyepatch.jpg',
  ),
  'strabismus': FactPhoto(
    asset: 'assets/images/facts/strabismus.jpg',
    author: 'Sgfin',
    license: 'CC BY-SA 4.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Esotropia.jpg',
  ),
  'keratoconus': FactPhoto(
    asset: 'assets/images/facts/keratoconus.jpg',
    author: 'William Charles Caccamise, Sr, MD',
    license: 'CC BY-SA 4.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:KeratoconusMunsonSignOS.jpg',
  ),
  'diabetic-retinopathy': FactPhoto(
    asset: 'assets/images/facts/diabetic-retinopathy.jpg',
    author: 'Shaofeng Hao, Changyan Liu, Na Li, Yanrong Wu, Dongdong Li, Qingyue Gao, Ziyou Yuan, Guanyan Li, Huilin Li, Jianzhou Yang, and Shengfu Fan.',
    license: 'CC BY 4.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Fundus_-_diabetic_retinopathy.png',
  ),
  'hypertensive-retinopathy': FactPhoto(
    asset: 'assets/images/facts/hypertensive-retinopathy.jpg',
    author: 'Frank Wood',
    license: 'CC BY 3.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Hypertensiveretinopathy.jpg',
  ),
  'macular-degeneration': FactPhoto(
    asset: 'assets/images/facts/macular-degeneration.jpg',
    author: 'Tmhlee',
    license: 'CC BY-SA 3.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:MacularDegenerationFundus.jpg',
  ),
  'retinitis-pigmentosa': FactPhoto(
    asset: 'assets/images/facts/retinitis-pigmentosa.jpg',
    author: 'Christian Hamel',
    license: 'CC BY 2.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Fundus_of_patient_with_retinitis_pigmentosa,_mid_stage.jpg',
  ),
  'foreign-body': FactPhoto(
    asset: 'assets/images/facts/foreign-body.jpg',
    author: 'Soldier of Wasteland',
    license: 'CC BY-SA 4.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Foreign_body_on_cornea.png',
  ),
  'cornea-transplant': FactPhoto(
    asset: 'assets/images/facts/cornea-transplant.jpg',
    author: 'John Ricks',
    license: 'Public domain',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Corneal_transplant.jpg',
  ),
  'pterygium': FactPhoto(
    asset: 'assets/images/facts/pterygium.jpg',
    author: 'Jmvaras José Miguel Varas, MD',
    license: 'CC BY 3.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Pterygium_Slitlamp.jpg',
  ),
  'blepharitis': FactPhoto(
    asset: 'assets/images/facts/blepharitis.jpg',
    author: 'Michael Corke',
    license: 'CC BY-SA 4.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Blepharitis_in_Left_eye.png',
  ),
  'stye': FactPhoto(
    asset: 'assets/images/facts/stye.jpg',
    author: 'Michal Klajban',
    license: 'CC BY-SA 3.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Hordeolum.JPG',
  ),
  'keratitis': FactPhoto(
    asset: 'assets/images/facts/keratitis.jpg',
    author: 'MohdHaneef01',
    license: 'CC BY 4.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Fluorescein-Stained_Central_Corneal_Epithelial_Defect_in_Infective_Keratitis.jpg',
  ),
  'orbital-cellulitis': FactPhoto(
    asset: 'assets/images/facts/orbital-cellulitis.jpg',
    author: 'Jonathan Trobe, M.D. - University of Michigan Kellogg Eye Center',
    license: 'CC BY 3.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Orbital_cellulitis_-_no_watermark.jpg',
  ),
  'graves-eye': FactPhoto(
    asset: 'assets/images/facts/graves-eye.jpg',
    author: 'CDC/Dr. Sellers/Emory University',
    license: 'Public domain',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Bilateral_exophthalmos.jpg',
  ),
  'ptosis': FactPhoto(
    asset: 'assets/images/facts/ptosis.jpg',
    author: 'Andrewya',
    license: 'Public domain',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Congenitalptosis.JPG',
  ),
  'retinal-detachment': FactPhoto(
    asset: 'assets/images/facts/retinal-detachment.jpg',
    author: 'Amaris5',
    license: 'CC BY-SA 4.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Rhegmatogene_amotio_retinae.jpg',
  ),
  'trachoma': FactPhoto(
    asset: 'assets/images/facts/trachoma.jpg',
    author: 'Otis Historical Archives Nat\'l Museum of Health & Medicine',
    license: 'CC BY 2.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Entropion_and_trichiasis_secondary_to_trachoma_A44-652-11.jpg',
  ),
  'eye-makeup': FactPhoto(
    asset: 'assets/images/facts/eye-makeup.jpg',
    author: 'Esra',
    license: 'Copyrighted free use',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Eye_makeup.jpg',
  ),
  'eye-allergy': FactPhoto(
    asset: 'assets/images/facts/eye-allergy.jpg',
    author: 'James Heilman, MD',
    license: 'CC BY-SA 4.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Allergicconjunctivitis.jpg',
  ),
  'night-blindness': FactPhoto(
    asset: 'assets/images/facts/night-blindness.jpg',
    author: 'https://www.myupchar.com/en',
    license: 'CC BY-SA 4.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Depiction_of_vision_of_a_person_suffering_from_night_blindness.png',
  ),
  'eye-pressure': FactPhoto(
    asset: 'assets/images/facts/eye-pressure.jpg',
    author: 'Tonywirthlin at English Wikipedia',
    license: 'CC BY-SA 3.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:PASCAL_SensorTip_on_eye.jpg',
  ),
  'visual-field-test': FactPhoto(
    asset: 'assets/images/facts/visual-field-test.jpg',
    author: 'RobertB3009',
    license: 'CC BY-SA 4.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Goldmann_perimeter_in_use.png',
  ),
  'nystagmus': FactPhoto(
    asset: 'assets/images/facts/nystagmus.jpg',
    author: 'Mr.Polaz',
    license: 'CC BY-SA 4.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Nystagmus_eye_movement.gif',
  ),
  'tear-duct-block': FactPhoto(
    asset: 'assets/images/facts/tear-duct-block.jpg',
    author: 'Natanalyzator',
    license: 'CC BY-SA 4.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Left_side_Dacryocystitis_woman_80_years.jpg',
  ),
  'subconjunctival-hemorrhage': FactPhoto(
    asset: 'assets/images/facts/subconjunctival-hemorrhage.jpg',
    author: 'FiP',
    license: 'CC BY-SA 3.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Subconjunctival_hemorrhage_01.jpg',
  ),
  'refractive-surgery': FactPhoto(
    asset: 'assets/images/facts/refractive-surgery.jpg',
    author: 'Peretz Partensky from San Francisco, USA',
    license: 'CC BY 2.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Lasik_eye_surgery.jpg',
  ),
  'corneal-abrasion': FactPhoto(
    asset: 'assets/images/facts/corneal-abrasion.jpg',
    author: 'James Heilman, MD',
    license: 'CC BY-SA 4.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Corneal_Abrasion_with_Fluorescein_Staining.jpg',
  ),
  'chemical-injury': FactPhoto(
    asset: 'assets/images/facts/chemical-injury.jpg',
    author: 'Tim Morris from Leicester, UK',
    license: 'CC BY 2.0',
    sourceUrl:
        'https://commons.wikimedia.org/wiki/File:Improvised_bandage_for_injured_eye.jpg',
  ),
};

FactPhoto? photoFor(EyeFact fact) => factPhotos[fact.id];
