//
//  DemoVODLibrary+Series.swift
//  PVR Client
//
//  The series of the demo On Demand library, none of them real (#17)
//

import Foundation

nonisolated extension DemoVODLibrary {
    static let series: [DemoVODTitle] = [
        DemoVODTitle(
            id: 6001, kind: .series, name: "The Quantum Detective", year: 2022, rating: "TV-14",
            genre: "Sci-Fi, Mystery", category: "Drama", minutes: 52,
            plot: "Detective Marsh solves every case and simultaneously doesn't. Until someone opens the evidence box, the butler both did it and has a solid alibi.",
            poster: "demo_series_quantum_poster.png", backdrop: "demo_series_quantum_fanart.png",
            seasons: [
                [
                    ("Schrödinger's Witness", "The only witness to a jewel heist is a cat who may or may not have been in the room."),
                    ("Spooky Action at a Crime Scene", "Two fingerprints, eleven light-years apart, belong to the same thumb."),
                    ("The Uncertainty Principal", "A school principal is definitely missing, but nobody can say how fast."),
                    ("Entangled", "Marsh's ex-partner is back, and every time he lies, she sneezes."),
                    ("Wave Goodbye", "The suspect collapses into a single location the moment somebody looks at him."),
                    ("Dead and Alive", "The season's victim files a complaint about the investigation into his own murder."),
                ],
                [
                    ("The Many Worlds Interrogation", "Marsh questions a suspect in every universe where she agreed to come downtown."),
                    ("Planck Length Arm of the Law", "A very, very small crime rocks the department."),
                    ("Superposition of Trust", "Internal Affairs is investigating Marsh, and also is Marsh."),
                    ("A Brief History of Crime", "A time-travelling pickpocket returns everything he hasn't stolen yet."),
                    ("Tunnel Vision", "The getaway driver drove straight through a wall. The wall has no comment."),
                    ("The Observer Effect", "The stakeout fails because watching the house changed where the house is."),
                ],
                [
                    ("Half-Life Sentence", "A prisoner is released exactly halfway, then halfway again."),
                    ("Heisenberg's Alibi", "The suspect knows exactly where he was, which means he has no idea when."),
                    ("Quark and Dagger", "A particle physicist is stabbed with something that has no mass."),
                    ("String Theory of the Case", "Marsh's evidence board needs eleven dimensions of red yarn."),
                    ("Dark Matters", "Ninety-five percent of the evidence is missing and always has been."),
                    ("The Parallel Alibi", "A murder suspect was provably in two cities at the same time."),
                ],
            ]
        ),
        DemoVODTitle(
            id: 6002, kind: .series, name: "Game of Thermostats", year: 2019, rating: "TV-PG",
            genre: "Drama, Comedy", category: "Drama", minutes: 58,
            plot: "Winter is coming, and so is the heating bill. In a draughty split-level, five family members wage a merciless war over one small dial on the hallway wall.",
            poster: "demo_vod_thermostats_poster.jpg", backdrop: "demo_vod_thermostats_backdrop.jpg",
            seasons: [
                [
                    ("Winter Is Coming, Put On a Sweater", "Dad discovers the dial has been moved to 23 and swears an oath."),
                    ("The Hallway Road", "An alliance forms between the basement and the upstairs bedroom."),
                    ("Lord Programmable", "A smart thermostat arrives. Nobody knows who holds the password."),
                    ("A Draught of Ice and Fire", "Grandma opens a window in January, for the air."),
                    ("You Win or You Shiver", "The season ends with a blanket nobody is willing to share."),
                ],
                [
                    ("The North Bedroom Remembers", "The coldest room in the house demands recognition."),
                    ("Blackwater Heater", "The hot water runs out during a critical shower."),
                    ("The Prince of Space Heaters", "A teenager brings a forbidden appliance into the realm."),
                    ("What Is Dead May Never Defrost", "Somebody finds what has been in the chest freezer since 2011."),
                    ("Valar Eco-Mode", "All men must economize."),
                ],
                [
                    ("The Rains of Air Conditioning", "Summer arrives and every alliance reverses overnight."),
                    ("Kissed by Fan", "An oscillating fan becomes the most powerful object in the kitchen."),
                    ("The Bill and the Maiden", "The utility statement arrives. A messenger is blamed."),
                    ("Second Sons, First Floor", "The middle child claims the room with the good vent."),
                    ("Mhysa Remote", "The remote for the wall unit is found, far too late."),
                ],
                [
                    ("The Long Nightlight", "A power cut plunges the house into honest conversation."),
                    ("A Knight of the Seven Settings", "A repair technician is treated as visiting royalty."),
                    ("The Bells of the Furnace", "It starts making that noise again."),
                    ("The Last of the Fleece", "There is one warm blanket left, and four people on the couch."),
                    ("The Iron Dial", "Someone finally sits on the armchair beside the thermostat. Reviews are mixed."),
                ],
            ]
        ),
        DemoVODTitle(
            id: 6003, kind: .series, name: "Breaking Bread", year: 2020, rating: "TV-14",
            genre: "Drama, Crime", category: "Drama", minutes: 47,
            plot: "A mild-mannered chemistry teacher learns he makes the purest sourdough in the south-west. Say his name: it's on the bakery awning.",
            poster: "demo_vod_breaking_bread_poster.jpg", backdrop: "demo_vod_breaking_bread_backdrop.jpg",
            seasons: [
                [
                    ("Pilot Light", "Walter proofs his first loaf in the back of a motorhome."),
                    ("Crust in the Bag", "A rival bakery sends a message. It's a baguette. It's stale."),
                    ("...And the Dough's in the River", "A whole batch has to disappear before the health inspector arrives."),
                    ("Gluten Man", "Walter insists he is in the bread business, not the flour business."),
                    ("Crazy Handful of Raisins", "Jesse adds raisins without asking, and there are consequences."),
                    ("A No-Rough-Stuff-Type Meal", "A simple brunch order gets out of hand."),
                ],
                [
                    ("Seven Thirty-Seven Grain", "The new loaf has a lot of seeds in it."),
                    ("Better Call Salt", "A lawyer explains that the starter is, legally, a pet."),
                    ("Four Days Proofing", "Walter and Jesse are stranded in the desert with nothing but a dutch oven."),
                    ("I Am the One Who Kneads", "Walter clarifies his role in the organisation."),
                    ("Half Measures of Flour", "A lesson about weighing your ingredients, delivered in a car park."),
                    ("Full Baker's Dozen", "Thirteen is the number. It was always the number."),
                ],
            ]
        ),
        DemoVODTitle(
            id: 6004, kind: .series, name: "House of Cardigans", year: 2021, rating: "TV-PG",
            genre: "Drama, Comedy", category: "Comedy", minutes: 44,
            plot: "Power. Betrayal. Merino. A ruthless treasurer will stop at nothing to become president of the Tuesday-afternoon knitting circle.",
            poster: "demo_vod_cardigans_poster.jpg", backdrop: "demo_vod_cardigans_backdrop.jpg",
            seasons: [
                [
                    ("Chapter Purl", "Frances is passed over for the cable-knit committee and looks directly at the camera."),
                    ("A Stitch in Time", "A leaked pattern destroys a promising cardigan career."),
                    ("Dropping a Stitch", "Somebody has been tampering with the communal yarn."),
                    ("The Whip Stitch", "Frances counts votes for the bake sale and finds she is two short."),
                    ("Casting Off", "The president resigns over the acrylic scandal."),
                ],
                [
                    ("Yarn Over", "A new member arrives who can crochet, which is technically allowed."),
                    ("The Gauge Swatch", "An investigation into why the charity scarf is four metres long."),
                    ("Blocking", "Frances pins down the opposition, and a damp shawl."),
                    ("Moth Season", "There is a mole in the knitting circle. Also moths."),
                    ("Bind Off", "The annual general meeting runs to almost forty minutes."),
                ],
                [
                    ("Intarsia", "Alliances shift as the circle attempts a reindeer."),
                    ("Second Sock Syndrome", "Nobody ever finishes the second one, and Frances knows why."),
                    ("Frogging", "Rip it, rip it. An entire season's work is unravelled in one evening."),
                    ("Steek", "A cardigan is cut straight down the middle, on purpose, in front of everyone."),
                    ("The Final Row", "Frances takes the big chair by the radiator."),
                ],
            ]
        ),
        DemoVODTitle(
            id: 6005, kind: .series, name: "The Great Canadian Shovel-Off", year: 2023, rating: "TV-G",
            genre: "Reality, Competition", category: "Reality", minutes: 41,
            plot: "Twelve amateur shovellers, one endless driveway. Judged on speed, edge crispness, and how sincerely they apologise to the snow.",
            poster: "demo_vod_shovel_off_poster.jpg", backdrop: "demo_vod_shovel_off_backdrop.jpg",
            seasons: [
                [
                    ("Powder Week", "The contestants meet the driveway. One of them brought a leaf blower."),
                    ("The Plough Wall", "The city plough passes at dawn and undoes everything."),
                    ("Ice Week", "Salt is rationed. Tempers are not."),
                    ("Sorry, You Go Ahead", "Two finalists spend eleven minutes letting each other go first."),
                    ("The Final Flurry", "A champion is crowned and handed a double-double."),
                ],
                [
                    ("Heavy Wet Stuff", "A new season opens with the worst kind of snow."),
                    ("Neighbour Week", "Contestants must shovel the driveway next door without being asked."),
                    ("The Roof Rake", "A controversial new tool divides the judges."),
                    ("Freezing Rain Delay", "Filming stops. Everyone goes inside for soup."),
                    ("The Polar Vortex Final", "It is -41 with the wind chill and the shovels are singing."),
                ],
            ]
        ),
        DemoVODTitle(
            id: 6006, kind: .series, name: "Stand-Up Spotlight", year: 2024, rating: "TV-14",
            genre: "Comedy", category: "Comedy", minutes: 28,
            plot: "New comedians, one microphone, and a stool nobody ever sits on. Recorded in front of a live audience that was promised free nachos.",
            poster: "demo_series_spotlight_image.png", backdrop: "demo_series_spotlight_fanart.png",
            seasons: [
                [
                    ("Airline Food, Revisited", "A comedian finally gets to the bottom of what the deal is."),
                    ("My Roommate, the Printer", "Seven minutes on a machine that only works when watched."),
                    ("Self-Checkout", "An unexpected item is in the bagging area. It's her dignity."),
                    ("Group Chat", "Forty-one unread messages and none of them say where dinner is."),
                    ("The Heckler Special", "The audience member in row two gets his own set."),
                ],
                [
                    ("Password Must Contain", "A special character, a number, and a piece of your soul."),
                    ("Ikea Maze", "A couple enters on Saturday morning. The marriage exits on Sunday."),
                    ("Reply All", "A cautionary tale performed entirely in the passive-aggressive voice."),
                    ("Hold Music", "Your call is important to us. A man loses a decade."),
                    ("Encore, Please Clap", "The season finale, with the stool finally used."),
                ],
            ]
        ),
    ]
}
