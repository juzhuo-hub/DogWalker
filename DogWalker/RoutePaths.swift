//
//  RoutePaths.swift
//  DogWalker
//
//  Generated with Claude Code (Anthropic's AI coding assistant).
//
//  Street-by-street walking paths for routes, so they follow real streets and
//  park paths on the map instead of cutting through blocks. Made once from
//  Apple Maps walking directions (MKDirections, walking) between the route's
//  turns, then saved here so the app needs no internet to draw them.
//  The GPX files in Simulation/ follow the same points.
//

import Foundation

enum RoutePaths {

    /// Clark Park Loop, 1.42 mi: from S 45th St & Baltimore Ave, north on 45th St,
    /// west on Spruce St, south on 47th St, east on Baltimore Ave, then a loop
    /// through Clark Park and back. Stays 117 m from the Baltimore Ave & 43rd St
    /// hotspot and 345 m from the Pine St & 42nd St hotspot.
    static let clarkParkLoop: [Coordinate] = [
        Coordinate(latitude: 39.948791, longitude: -75.213091),
        Coordinate(latitude: 39.948862, longitude: -75.212979),
        Coordinate(latitude: 39.948884, longitude: -75.213006),
        Coordinate(latitude: 39.948905, longitude: -75.213034),
        Coordinate(latitude: 39.949057, longitude: -75.213071),
        Coordinate(latitude: 39.949063, longitude: -75.213016),
        Coordinate(latitude: 39.949081, longitude: -75.212915),
        Coordinate(latitude: 39.949128, longitude: -75.212942),
        Coordinate(latitude: 39.949199, longitude: -75.212941),
        Coordinate(latitude: 39.949435, longitude: -75.212910),
        Coordinate(latitude: 39.950297, longitude: -75.212719),
        Coordinate(latitude: 39.951816, longitude: -75.212402),
        Coordinate(latitude: 39.952799, longitude: -75.212195),
        Coordinate(latitude: 39.952875, longitude: -75.212179),
        Coordinate(latitude: 39.952888, longitude: -75.212291),
        Coordinate(latitude: 39.953120, longitude: -75.214149),
        Coordinate(latitude: 39.952997, longitude: -75.214175),
        Coordinate(latitude: 39.952061, longitude: -75.214373),
        Coordinate(latitude: 39.950545, longitude: -75.214688),
        Coordinate(latitude: 39.949013, longitude: -75.215010),
        Coordinate(latitude: 39.948899, longitude: -75.215018),
        Coordinate(latitude: 39.948848, longitude: -75.215011),
        Coordinate(latitude: 39.948867, longitude: -75.214832),
        Coordinate(latitude: 39.949028, longitude: -75.213280),
        Coordinate(latitude: 39.948878, longitude: -75.213254),
        Coordinate(latitude: 39.948759, longitude: -75.213143),
        Coordinate(latitude: 39.948791, longitude: -75.213091),
        Coordinate(latitude: 39.948862, longitude: -75.212979),
        Coordinate(latitude: 39.948827, longitude: -75.212934),
        Coordinate(latitude: 39.948684, longitude: -75.212749),
        Coordinate(latitude: 39.948742, longitude: -75.212666),
        Coordinate(latitude: 39.948800, longitude: -75.212584),
        Coordinate(latitude: 39.948724, longitude: -75.212493),
        Coordinate(latitude: 39.946714, longitude: -75.210112),
        Coordinate(latitude: 39.947042, longitude: -75.209450),
        Coordinate(latitude: 39.947201, longitude: -75.209304),
        Coordinate(latitude: 39.947338, longitude: -75.209455),
        Coordinate(latitude: 39.947609, longitude: -75.209642),
        Coordinate(latitude: 39.948081, longitude: -75.209774),
        Coordinate(latitude: 39.948389, longitude: -75.209797),
        Coordinate(latitude: 39.948381, longitude: -75.210028),
        Coordinate(latitude: 39.948381, longitude: -75.210260),
        Coordinate(latitude: 39.948429, longitude: -75.210262),
        Coordinate(latitude: 39.949060, longitude: -75.211008),
        Coordinate(latitude: 39.949257, longitude: -75.211222),
        Coordinate(latitude: 39.949254, longitude: -75.211252),
        Coordinate(latitude: 39.949051, longitude: -75.213070),
        Coordinate(latitude: 39.948905, longitude: -75.213034),
        Coordinate(latitude: 39.948862, longitude: -75.212979),
        Coordinate(latitude: 39.948791, longitude: -75.213091),
    ]

    /// Baltimore Ave Loop, 0.89 mi: starts on Baltimore Ave at 44th St, about a minute's
    /// walk (170 m) before the Baltimore Ave & 43rd St hotspot, so the hotspot warning shows
    /// up quickly in a demo. East on Baltimore Ave (partly on the Clark Park path beside it)
    /// to 43rd St, north on 43rd St, west on Spruce St, south on 45th St, then east on
    /// Baltimore Ave back to the start. Passes about 2 m from the hotspot (and 146 m from
    /// Pine St & 42nd St). Simulation/BaltimoreAveLoop.gpx follows the same points.
    static let baltimoreAveLoop: [Coordinate] = [
        Coordinate(latitude: 39.949207, longitude: -75.211171),
        Coordinate(latitude: 39.949060, longitude: -75.211008),
        Coordinate(latitude: 39.949070, longitude: -75.210663),
        Coordinate(latitude: 39.949070, longitude: -75.210318),
        Coordinate(latitude: 39.949115, longitude: -75.210120),
        Coordinate(latitude: 39.949161, longitude: -75.210015),
        Coordinate(latitude: 39.949220, longitude: -75.209882),
        Coordinate(latitude: 39.949232, longitude: -75.209709),
        Coordinate(latitude: 39.949279, longitude: -75.209575),
        Coordinate(latitude: 39.949326, longitude: -75.209440),
        Coordinate(latitude: 39.949391, longitude: -75.209383),
        Coordinate(latitude: 39.949569, longitude: -75.209240),
        Coordinate(latitude: 39.950654, longitude: -75.209290),
        Coordinate(latitude: 39.951327, longitude: -75.209329),
        Coordinate(latitude: 39.952294, longitude: -75.209275),
        Coordinate(latitude: 39.952513, longitude: -75.209253),
        Coordinate(latitude: 39.952595, longitude: -75.209909),
        Coordinate(latitude: 39.952875, longitude: -75.212179),
        Coordinate(latitude: 39.952739, longitude: -75.212208),
        Coordinate(latitude: 39.952078, longitude: -75.212347),
        Coordinate(latitude: 39.950297, longitude: -75.212719),
        Coordinate(latitude: 39.949435, longitude: -75.212910),
        Coordinate(latitude: 39.949128, longitude: -75.212942),
        Coordinate(latitude: 39.949075, longitude: -75.212909),
        Coordinate(latitude: 39.949072, longitude: -75.212935),
        Coordinate(latitude: 39.949051, longitude: -75.213070),
        Coordinate(latitude: 39.948905, longitude: -75.213034),
        Coordinate(latitude: 39.948862, longitude: -75.212979),
        Coordinate(latitude: 39.948862, longitude: -75.212979),
        Coordinate(latitude: 39.948884, longitude: -75.213006),
        Coordinate(latitude: 39.948905, longitude: -75.213034),
        Coordinate(latitude: 39.949057, longitude: -75.213071),
        Coordinate(latitude: 39.949063, longitude: -75.213016),
        Coordinate(latitude: 39.949250, longitude: -75.211218),
        Coordinate(latitude: 39.949207, longitude: -75.211171),
    ]
}
