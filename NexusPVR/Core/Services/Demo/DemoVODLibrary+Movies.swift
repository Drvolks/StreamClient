//
//  DemoVODLibrary+Movies.swift
//  PVR Client
//
//  The movies of the demo On Demand library, none of them real (#17)
//

import Foundation

nonisolated extension DemoVODLibrary {
    static let movies: [DemoVODTitle] = [
        DemoVODTitle(
            id: 5001, kind: .movies, name: "The Fast and the Curious", year: 2019, rating: "PG",
            genre: "Action, Comedy", category: "Action & Adventure", minutes: 107,
            plot: "A driving instructor with a need for answers pursues the one student who has never, not once, used a turn signal. The chase tops out at 38 km/h.",
            director: "Justin Linger", actors: "Vin Petrol, Paula Walkman, Michelle Roadrageuez",
            poster: "demo_vod_fast_curious_poster.jpg", backdrop: "demo_vod_fast_curious_backdrop.jpg"
        ),
        DemoVODTitle(
            id: 5002, kind: .movies, name: "Paranormal Accountant", year: 2021, rating: "14A",
            genre: "Horror, Comedy", category: "Thrillers & Chillers", minutes: 94,
            plot: "The receipts are moving on their own. A night auditor discovers that a 1987 expense report was never approved — and it wants closure.",
            director: "Oren Ledger", actors: "Katie Fiscal, Micah Sloane-Deductible",
            poster: "demo_vod_paranormal_accountant_poster.jpg", backdrop: "demo_vod_paranormal_accountant_backdrop.jpg"
        ),
        DemoVODTitle(
            id: 5003, kind: .movies, name: "Mission: Improbable", year: 2018, rating: "PG",
            genre: "Action, Thriller", category: "Action & Adventure", minutes: 128,
            plot: "Agent Ethan Hunch has one night to return a library book that is twenty-two years overdue. The late fee could bring down a government.",
            director: "Christopher McQuarrel", actors: "Tom Snooze, Rebecca Fergusoon, Ving Rhymes",
            poster: "demo_vod_mission_improbable_poster.jpg", backdrop: "demo_vod_mission_improbable_backdrop.jpg"
        ),
        DemoVODTitle(
            id: 5004, kind: .movies, name: "Lord of the Onion Rings", year: 2003, rating: "PG",
            genre: "Fantasy, Adventure", category: "Action & Adventure", minutes: 201,
            plot: "One ring to fry them all. A reluctant line cook must carry the last onion ring across the food court and cast it back into the deep fryer where it was made.",
            director: "Peter Snackson", actors: "Elijah Would, Sir Ian McKettle, Viggo Morsel",
            poster: "demo_vod_onion_rings_poster.jpg", backdrop: "demo_vod_onion_rings_backdrop.jpg"
        ),
        DemoVODTitle(
            id: 5005, kind: .movies, name: "Jurassic Parking", year: 2015, rating: "PG",
            genre: "Adventure, Sci-Fi", category: "Action & Adventure", minutes: 124,
            plot: "The dinosaurs were never the problem. Four thousand visitors, one hundred and twelve parking spots, and a velociraptor who has learned to validate tickets.",
            director: "Colin Towaway", actors: "Chris Spratt, Bryce Dallas Coward, Jeff Goldbloom",
            poster: "demo_vod_jurassic_parking_poster.jpg", backdrop: "demo_vod_jurassic_parking_backdrop.jpg"
        ),
        DemoVODTitle(
            id: 5006, kind: .movies, name: "The Silence of the Yams", year: 1991, rating: "14A",
            genre: "Thriller", category: "Thrillers & Chillers", minutes: 118,
            plot: "A rookie produce inspector consults a brilliant, imprisoned chef to work out why the root vegetables at the farmers' market have stopped talking.",
            director: "Jonathan Dimmer", actors: "Jodie Roster, Anthony Hopkiln",
            poster: "demo_vod_silence_yams_poster.jpg", backdrop: "demo_vod_silence_yams_backdrop.jpg"
        ),
        DemoVODTitle(
            id: 5007, kind: .movies, name: "Gone with the Wi-Fi", year: 2022, rating: "G",
            genre: "Drama, Romance", category: "Drama", minutes: 142,
            plot: "When the router dies during a snowstorm, a family of five is forced to endure forty-eight hours of eye contact. Frankly, my dear, the modem doesn't give a ping.",
            director: "Victoria Flemish", actors: "Clark Cable, Vivien Lag",
            poster: "demo_vod_gone_wifi_poster.jpg", backdrop: "demo_vod_gone_wifi_backdrop.jpg"
        ),
        DemoVODTitle(
            id: 5008, kind: .movies, name: "A Fistful of Coupons", year: 1964, rating: "PG",
            genre: "Western", category: "Drama", minutes: 99,
            plot: "A stranger with no name and a binder full of expired savings rides into a town where two rival grocers refuse to price-match.",
            director: "Sergio Leoni", actors: "Clint Westwood, Gian Maria Bolognese",
            poster: "demo_vod_fistful_coupons_poster.jpg", backdrop: "demo_vod_fistful_coupons_backdrop.jpg"
        ),
        DemoVODTitle(
            id: 5009, kind: .movies, name: "Sharkcano vs. Mild Weather", year: 2020, rating: "14A",
            genre: "Disaster, Comedy", category: "Comedy", minutes: 88,
            plot: "A volcano full of sharks threatens the coast. Fortunately the forecast calls for light drizzle and a pleasant breeze, and the sharks find it all very calming.",
            director: "Anthony C. Ferrantic", actors: "Ian Zeering, Tara Reef",
            poster: "demo_vod_sharkcano_poster.jpg", backdrop: "demo_vod_sharkcano_backdrop.jpg"
        ),
        DemoVODTitle(
            id: 5010, kind: .movies, name: "Extreme Ironing: The Movie", year: 2024, rating: "PG",
            genre: "Sports, Documentary", category: "Comedy", minutes: 96,
            plot: "The true story of the team that pressed a dress shirt on the summit of a mountain, mid-avalanche, with no starch. Based on the hit championship broadcast.",
            director: "Flat Stanley Kubrick", actors: "Steam Jobs, Wrinkle Kidman",
            poster: "demo_vod_extreme_ironing_poster.jpg", backdrop: "demo_vod_extreme_ironing_backdrop.jpg"
        ),
    ]
}
