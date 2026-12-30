"""SPLIT SECOND's cars: which generator specs to build, and the extra bodies this game adds
(a street coupe to start with, and everyday traffic: sedan, van, box truck)."""
from halcyon.carbody import CarShape
from halcyon.cars import CARS

CARS['hoshida-raiko'] = {
    'name': 'Hoshida Raiko 24',
    'paint': 0xE8ECF0, 'metallic': 0.35, 'accent': 0x101010,
    'rim': 0x3A3D42, 'rim_rough': 0.28, 'caliper': 0xD92B1C, 'rim_style': 'split', 'spokes': 10,
    'exhausts': 2, 'exhaust_vs': [-0.50, 0.50], 'exhaust_r': 0.045,
    'shape': CarShape(
        length=4.32, width=1.80, height=1.29, wheelbase=2.55, track_f=1.53, track_r=1.54,
        tire_r=0.325, tire_w_f=0.235, tire_w_r=0.255, clearance=0.12,
        front_overhang=0.90, style='fastback', doors=2,
        nose_z=0.45, hood_front_z=0.66, cowl_back=0.66, cowl_z=0.87, windshield_slope=0.54,
        roof_len=0.62, rear_slope=0.46, roof_drop=0.05, deck_z=0.94, tail_z=0.92, belt_z=0.83, shoulder_z=0.70,
        tumblehome=0.40, shoulder_inset=0.075, crown=0.04, roof_crown=0.06,
        nose_taper=0.12, nose_lean=0.55, nose_under=0.9, nose_round=0.28, tail_round=0.14, tail_lean=0.05, tail_taper=0.05,
        edge_k=0.03, haunch_r=0.065, haunch_f=0.05, fender_crown=0.035, hood_bulge=0.015, arch_gap=0.035, arch_lip=0.014,
        ducktail=0.02,
    ),
    'look': {
        'headlights': 'slim', 'hl_v0': 0.40, 'hl_in': 0.07, 'hl_drop': 0.05, 'hl_h': 0.026, 'hl_h1': 0.014, 'hl_rise': 0.05, 'drl': 'rim',
        'taillights': 'clusters', 'tl_w': 0.42, 'tl_h': 0.045, 'tl_z': 0.80,
        'grille': 'none', 'intake': 'triple', 'i_v': 0.42, 'hood_vents': True, 'hv_v': 0.28, 'fender_vent': True,
    },
    'parts': [('wing', {'u_from_tail': 0.20, 'height': 0.16, 'chord': 0.20, 'post_v': 0.48, 'mat': 'Gloss', 'plate_h': 0.10}),
              ('badge', {'front_z': 0.60, 'rear_z': 0.82})],
}

CARS['halden-linea'] = {
    'name': 'Halden Linea',
    'paint': 0x8A9098, 'metallic': 0.5,
    'rim': 0xB4B8BE, 'rim_style': 'five', 'spokes': 5, 'caliper': 0x55585C, 'calipers': False,
    'exhausts': 1, 'exhaust_v': -0.52, 'exhaust_r': 0.032,
    'shape': CarShape(
        length=4.72, width=1.82, height=1.45, wheelbase=2.80, track_f=1.57, track_r=1.57,
        tire_r=0.325, tire_w_f=0.215, tire_w_r=0.215, clearance=0.15,
        front_overhang=0.92, style='notch', doors=4,
        nose_z=0.52, hood_front_z=0.76, cowl_back=0.55, cowl_z=0.97, windshield_slope=0.52,
        roof_len=1.05, rear_slope=0.50, roof_drop=0.05, deck_z=1.03, tail_z=1.00, belt_z=0.93, shoulder_z=0.78,
        tumblehome=0.32, shoulder_inset=0.065, crown=0.03, roof_crown=0.05,
        nose_taper=0.12, nose_lean=0.5, nose_under=0.7, nose_round=0.26, tail_round=0.14, tail_lean=0.04, tail_taper=0.05,
        edge_k=0.035, haunch_r=0.025, haunch_f=0.02, fender_crown=0.02, hood_bulge=0.0, arch_gap=0.04, arch_lip=0.008,
        ducktail=0.01,
    ),
    'look': {
        'headlights': 'slim', 'hl_v0': 0.44, 'hl_in': 0.08, 'hl_drop': 0.07, 'hl_h': 0.036, 'hl_h1': 0.022, 'hl_rise': 0.04,
        'taillights': 'clusters', 'tl_w': 0.40, 'tl_h': 0.06, 'tl_z': 0.86,
        'grille': 'upper', 'g_v': 0.38, 'g_z0': 0.50, 'g_z1': 0.70, 'g_round': 0.03, 'intake': 'wide', 'b_pillar': -0.18,
    },
    'parts': [],
}

CARS['stallworth-courier'] = {
    'name': 'Stallworth Courier',
    'paint': 0xE6E8EA, 'metallic': 0.0,
    'rim': 0x8A8E94, 'rim_style': 'steel', 'spokes': 6, 'sidewall': 0.40, 'calipers': False,
    'exhausts': 1, 'exhaust_v': -0.60,
    'shape': CarShape(
        length=5.50, width=2.02, height=2.42, wheelbase=3.45, track_f=1.73, track_r=1.73,
        tire_r=0.35, tire_w_f=0.225, tire_w_r=0.225, clearance=0.20,
        front_overhang=0.92, style='suv', doors=2,
        nose_z=0.72, hood_front_z=1.06, cowl_back=0.05, cowl_z=1.32, windshield_slope=1.15,
        rear_base=0.03, rear_slope=18.0, roof_drop=0.0, deck_z=1.36, tail_z=1.30, belt_z=1.28, shoulder_z=1.02,
        tumblehome=0.07, shoulder_inset=0.03, crown=0.02, roof_crown=0.03,
        nose_taper=0.09, nose_lean=0.30, nose_under=0.45, nose_round=0.18, tail_round=0.03, tail_lean=0.0, tail_taper=0.02,
        edge_k=0.035, haunch_r=0.0, haunch_f=0.0, fender_crown=0.01, sill_tuck=0.03, upper_tuck=0.01,
        hood_bulge=0.0, arch_gap=0.05, arch_lip=0.010, ducktail=0.0, cabin_taper_f=0.02, cabin_taper_r=0.01, mirror_scale=1.4,
    ),
    'look': {
        'headlights': 'rect', 'hl_v': 0.72, 'hl_z': 0.93, 'hl_w': 0.15, 'hl_h': 0.09, 'hl_round': 0.03,
        'taillights': 'vertical', 'tl_z0': 0.95, 'tl_z1': 1.55, 'tl_w': 0.10,
        'grille': 'upper', 'g_v': 0.50, 'g_z0': 0.74, 'g_z1': 0.90, 'g_round': 0.03,
        'intake': 'none', 'sills': False, 'splitter': False, 'diffuser': False, 'cladding': True, 'clad_h': 0.12,
        'pf_z': 0.56, 'pr_z': 0.80, 'b_pillar': 9.0, 'c_pillar_u': 9.0, 'panel_u': 0.42,
    },
    'parts': [],
}

CARS['ironbark-hauler'] = {
    'name': 'Ironbark Hauler',
    'paint': 0xD8DCE0, 'metallic': 0.0,
    'rim': 0xC0C4C8, 'rim_style': 'steel', 'spokes': 8, 'sidewall': 0.42, 'calipers': False,
    'exhausts': 1, 'exhaust_v': -0.60,
    'shape': CarShape(
        length=7.30, width=2.18, height=2.42, wheelbase=4.25, track_f=1.82, track_r=1.80,
        tire_r=0.43, tire_w_f=0.265, tire_w_r=0.33, clearance=0.30,
        front_overhang=1.02, style='pickup', doors=2,
        nose_z=0.86, hood_front_z=1.24, cowl_back=0.12, cowl_z=1.46, windshield_slope=1.6,
        bed_len=4.75, bed_floor=0.90, deck_z=1.0, tail_z=0.98, belt_z=1.42, shoulder_z=1.12,
        tumblehome=0.08, shoulder_inset=0.035, crown=0.015, roof_crown=0.03,
        nose_taper=0.07, nose_lean=0.20, nose_under=0.4, nose_round=0.14, tail_round=0.02, tail_lean=0.0, tail_taper=0.01,
        edge_k=0.03, haunch_r=0.0, haunch_f=0.0, fender_crown=0.01, hood_bulge=0.0, sill_tuck=0.03, upper_tuck=0.01,
        arch_gap=0.06, arch_lip=0.012, mirror_scale=1.7,
    ),
    'look': {
        'headlights': 'rect', 'hl_v': 0.76, 'hl_z': 1.02, 'hl_w': 0.17, 'hl_h': 0.08, 'hl_round': 0.03,
        'grille': 'big', 'g_v': 0.50, 'g_z0': 0.80, 'g_z1': 1.12, 'g_round': 0.03,
        'taillights': 'vertical', 'tl_z0': 0.62, 'tl_z1': 0.86, 'tl_w': 0.14,
        'intake': 'none', 'cladding': True, 'clad_h': 0.12, 'splitter': False, 'sills': False, 'diffuser': False,
        'pf_z': 0.62, 'pr_z': 0.75, 'b_pillar': 1.4, 'door_rear': 1.5,
    },
    'parts': [],
    'cargo_box': {'z0': 0.94, 'z1': 3.35, 'half': 1.18},
}

PLAYER = ['hoshida-raiko', 'hoshida-kiri-rs', 'stallworth-ironside-454', 'halden-aster-gt', 'orsini-saetta', 'arcline-vanta']
TRAFFIC = ['halden-linea', 'aurelle-pico', 'nordvik-kyst-sport', 'nordvik-varg', 'ironbark-ridgeback', 'stallworth-prairie', 'stallworth-courier', 'ironbark-hauler']
