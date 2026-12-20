"""The four orders. +Y faces the camera, +X is the shield side. Keep build_models.RIGS pivots."""
from math import cos, sin, tau

import bmesh
import mathutils
import lowpoly as lp

INK = (0.065, 0.083, 0.125)
MAIL = (0.16, 0.21, 0.28)
PLATE = (0.29, 0.38, 0.47)
EDGE = (0.68, 0.77, 0.81)
GOLD = (0.83, 0.58, 0.29)
BRASS = (0.58, 0.35, 0.16)
PEARL = (0.72, 0.695, 0.62)
ICE = (0.075, 0.77, 0.97)
FIRE = (1.0, 0.55, 0.15)
VIOLET = (0.78, 0.46, 1.0)
SILK = (0.82, 0.9, 1.0)


def plate(xyz, points, color, depth=0.03, ridge=0.02, team=False, glow=False):
    """Convex folded metal or fabric panel in the XZ plane, closed back and raised central facet."""
    bm = bmesh.new()
    rings = [[bm.verts.new((x, y, z)) for x, z in points] for y in (-depth, 0)]
    center = bm.verts.new((0, ridge, 0))
    bm.faces.new(rings[0])
    for i in range(len(points)):
        a, b = rings
        bm.faces.new((a[i-1], a[i], b[i], b[i-1]))
        bm.faces.new((b[i-1], b[i], center))
    return lp._finish(lp._object(bm, mathutils.Matrix.Translation(xyz)), color, team,
                      ao=0 if glow else 0.32, smooth=False)


def jewel(x, y, z, w, h, color):
    for scale, c, d in [(1.25, GOLD, 0), (1, color, 0.012)]:
        plate((x, y+d, z), [(0, h*scale), (w*scale, 0), (0, -h*scale), (-w*scale, 0)],
              c, 0.014, w*0.65, glow=d > 0)


def line(points, r=0.009, color=GOLD):
    lp.tube(points, r, color, seg=6)


def mantle(width, length, color, split=False):
    """Continuous pleated cloth with two faces, a sewn border and a woven spearhead."""
    lp.group("mantle")

    def drape(u, t, back=0):
        # Shoulder yoke, billowing middle and asymmetric tails. Rings also define bend weights.
        fold = cos(u * tau * 2.6 + 0.65*t)
        drop = 0.11 * abs(u) + (0.26 * max(0, 1-abs(u)*3) if split else 0)
        x = width*u*(0.64+0.51*t) + 0.065*t*t
        y = -0.176 - 0.34*t - 0.071*sin(t*3.14) + (0.015+0.034*t)*fold
        return (x, y-back, 1.49 - length*t + drop*t**4)

    bm = bmesh.new()
    rings = [[ [bm.verts.new(drape(i/12, j/12, b)) for i in range(-12,13)]
               for j in range(13)] for b in (0,0.012)]
    for side in rings:
        for j in range(12):
            for i in range(24):
                bm.faces.new((side[j][i], side[j][i+1], side[j+1][i+1], side[j+1][i]))
    for j in (0,-1):
        a,b = rings
        for i in range(24):
            bm.faces.new((a[j][i],b[j][i],b[j][i+1],a[j][i+1]))
        for i in range(12):
            bm.faces.new((a[i][j],b[i][j],b[i+1][j],a[i+1][j]))
    lp._finish(lp._object(bm, mathutils.Matrix.Identity(4)), color, False)
    for t in (0.93,0.986):
        line([drape(i/12,t,0.017) for i in range(-12,13)],0.009)
    for sign in (-1,1):
        for u in (0.89,1.0):
            line([drape(sign*u,j/12,0.017) for j in range(13)],0.009)
        for row in range(3):
            line([drape(sign*i/16, 0.64-row*0.09-i*0.014,0.019) for i in range(12)],0.011)
    with lp.frame(drape(0,0.33,0.042),(12,0,180)):
        jewel(0,0,0,0.061,0.145, ICE if not split else VIOLET)


def legs(w, metal):
    for s in (-1,1):
        lp.group("leg_l" if s > 0 else "leg_r")
        x = w*s
        lp.capsule((x*0.84,0,0.88),(x,0.04,0.48),0.106,INK,radius2=0.092,seg=10)
        lp.cyl((x,0,0.55),0.108,0.026,BRASS,verts=10)
        lp.group("shin_l" if s > 0 else "shin_r")
        lp.capsule((x,0.04,0.48),(x*1.11,-0.01,0.11),0.092,INK,radius2=0.072,seg=10)
        lp.lathe((x*1.07,0,0),[(0.09,0.09),(0.087,0.19),(0.117,0.38),(0.10,0.435)],metal,seg=10)
        for z,r in [(0.16,0.091),(0.36,0.119)]:
            lp.cyl((x*1.07,0,z),r,0.026,BRASS,verts=10)
        jewel(x,0.135,0.45,0.083,0.127,metal)
        lp.group("foot_l" if s > 0 else "foot_r")
        lp.box((x*1.11,0.045,0.072),(0.19,0.32,0.136),MAIL,bevel=0.045)
        lp.box((x*1.11,0.05,0.028),(0.20,0.33,0.05),INK,bevel=0.014)
    lp.group("body")


def breast(w, metal, gem, cloth, robe=False):
    lp.group("body")
    if robe:
        lp.group("robe")
        lp.lathe((0,0,0),[(0.39,0.03),(0.394,0.12),(0.315,0.54),(0.205,1.04)],cloth,
                 seg=32,wobble=0.095)
        for z,r in [(0.055,0.401),(0.115,0.397),(0.14,0.39)]:
            lp.torus((0,0,z),r,0.009,GOLD,ring=5)
        for i in range(12):
            with lp.frame((0,0,0),(0,0,i*30)):
                line([(0,0.405,0.11),(0,0.346,0.49),(0,0.226,0.94)],0.008,BRASS)
        with lp.frame((0,0.343,0.54),(12,0,0)):
            plate((0,0,0),[(-0.075,0.42),(0.075,0.42),(0.12,-0.30),(0,-0.46),(-0.12,-0.30)],
                  SILK, team=True)
            jewel(0,0.026,-0.18,0.045,0.14,gem)
    lp.group("body")
    lp.lathe((0,0,0),[(0.23,0.76),(0.20,0.95),(0.22,1.1),(w,1.31),(w*0.86,1.44),(0.13,1.52)],
             MAIL,scale=(1,0.74,1))
    for i in range(3):
        r=0.236+i*0.026
        z=0.98+i*0.087
        lp.lathe((0,0,z),[(r*0.89,0),(r,0.055),(r*0.98,0.11)],metal,seg=12,scale=(1,0.75,1))
    for s in (-1,1):
        with lp.frame((s*w*0.47,0.14,1.31),(0,0,-s*26)):
            plate((0,0,0),[(-w*0.51,0.11),(0,0.16),(w*0.53,0.11),(w*0.52,-0.04),(0,-0.17),(-w*0.54,-0.06)],
                  metal,0.106,0.098)
        line([(0,w*0.74,1.12),(s*0.15,0.231,1.215),(s*w,0.134,1.365)],0.014)
        if not robe:
            with lp.frame((s*0.22,0.074,0.755),(0,-s*16,-s*37)):
                plate((0,0,0),[(-0.12,0.13),(0.1,0.13),(0.127,-0.11),(0,-0.18),(-0.123,-0.09)],metal,0.046)
                line([(-0.11,0.01,-0.065),(0,0.01,-0.14),(0.1,0.01,-0.08)])
    lp.cyl((0,0,0.91),0.246,0.105,INK,verts=14)
    for z in (0.858,0.958):
        lp.torus((0,0,z),0.24,0.013,BRASS,ring=6)
    jewel(0,0.252,0.91,0.072,0.067,GOLD)
    jewel(0,max(w*0.74,0.238),1.315,0.07,0.129,gem)
    for z,r in [(1.48,0.20),(1.51,0.18)]:
        lp.torus((0,0,z),r,0.028,cloth,scale=(1.22,0.94,1))


def arms(w, metal, gem, heavy=False):
    for s in (-1,1):
        lp.group("arm_l" if s>0 else "arm_r")
        x=s*w
        lp.capsule((x,0,1.38),(x+s*0.045,0,1.12),0.096,INK,radius2=0.08,seg=10)
        lp.group("elbow_l" if s>0 else "elbow_r")
        lp.capsule((x+s*0.045,0,1.12),(x+s*0.04,0.15,0.87),0.08,INK,radius2=0.066,seg=8)
        with lp.frame((x+s*0.04,0.08,1.0),(31,0,0)):
            lp.cyl((0,0,0),0.079,0.235,metal,radius2=0.098,verts=10)
            for z,r in [(-0.1,0.085),(0.085,0.103)]:
                lp.cyl((0,0,z),r,0.032,GOLD,verts=10)
        lp.group("hand_l" if s>0 else "hand_r")
        lp.ball((x+s*0.04,0.15,0.846),(0.077,0.079,0.095),MAIL)
        for i in range(3):
            lp.box((x+s*0.04,0.219,0.80+i*0.036),(0.106,0.047,0.028),metal,bevel=0.009)
        lp.group("arm_l" if s>0 else "arm_r")
        r = 0.235 if heavy else 0.154
        with lp.frame((x,0,1.39),(0,s*18,0)):
            for i in range(3):
                z=-0.17+i*0.09
                rad=r*(0.78+i*0.11)
                lp.lathe((0,0,z),[(rad,0),(rad,0.036),(rad*0.81,0.125),(rad*0.36,0.174)],
                         metal,seg=10,scale=(1,0.92,1))
                lp.cyl((0,0,z+0.012),rad+0.004,0.025,GOLD if i==2 else BRASS,verts=10,bevel=0.005)
            jewel(0,r*0.916,0.046,0.038,0.065,gem)
        if heavy:
            for j in range(3):
                lp.blade((x+s*(0.09+j*0.042),-0.1+j*0.09,1.47),0.245-j*0.047,0.084,0.042,
                         GOLD if j==0 else PLATE,rot=(114,s*28,0),tip=0.8)


def mask(metal, gem, hood=False):
    lp.group("head")
    lp.lathe((0,0,0),[(0.106,1.493),(0.155,1.57),(0.176,1.719),(0.161,1.8),(0.077,1.874),(0.012,1.89)],
             metal,scale=(1,1.09,1),seg=12)
    plate((0,0.18,1.675),[(-0.146,0.069),(0.146,0.069),(0.12,-0.065),(0,-0.151),(-0.12,-0.065)],INK,0.095)
    for s in (-1,1):
        line([(0.022*s,0.208,1.676),(0.10*s,0.20,1.70)],0.012,gem)
        line([(0,0.225,1.697),(s*0.125,0.181,1.754),(s*0.167,0.01,1.762)],0.016,GOLD)
        if not hood:
            plate((0.116*s,0.147,1.623),[(-0.055,0.044),(0.055,0.044),(0.044,-0.107),(0,-0.136),(-0.044,-0.09)],metal)
        else:
            lp.tube([(0,0.113,1.874),(s*0.154,0.1,1.756),(s*0.17,0.125,1.625),(s*0.19,0.03,1.488)],
                    [0.07,0.065,0.05,0.09],metal)
    if not hood:
        plate((0,0.208,1.617),[(-0.105,0.021),(0.105,0.021),(0.074,-0.071),(0,-0.125),(-0.074,-0.071)],metal,0.07,0.042)
        line([(0,0.155,1.82),(0,0.223,1.715),(0,0.256,1.622),(0,0.211,1.50)],0.013,GOLD)
    jewel(0,0.193,1.767,0.028,0.046,gem)


def iron_guard():
    legs(0.19,PLATE)
    mantle(0.385,1.25,(0.54,0.084,0.12))
    breast(0.367,PLATE,ICE,INK)
    arms(0.43,PLATE,ICE,True)
    mask(PLATE,ICE)
    for s in (-1,1):
        lp.tube([(s*0.153,0,1.71),(s*0.21,-0.013,1.798),(s*0.219,-0.047,1.917),
                 (s*0.186,-0.081,2.038)],[0.046,0.05,0.033,0.002],GOLD,seg=6)
    for i in range(4):
        lp.tube([(0,0.06,1.867),(0,-0.043,2.025),(0,-0.20,2.005-i*0.04),
                 (0.024*i,-0.41,1.74-i*0.084)],[0.034,0.06,0.061,0.003],(0.76,0.085,0.11),seg=7)
    # Hammer guard: a fluted steel comb protecting the base of the plume.
    for s in (-1,1):
        for i in range(3):
            line([(0.135*s,0.134,1.74-i*0.038),(0.186*s,0.018,1.79-i*0.038),
                  (0.14*s,-0.162,1.84-i*0.038)],0.017,EDGE if not i else BRASS)
    lp.group("hand_l")
    with lp.frame((0.55,0.345,0.96),(0,0,-18)):
        shape=[(0,0.604),(0.365,0.454),(0.328,0.015),(0.228,-0.305),(0,-0.624),
               (-0.228,-0.305),(-0.328,0.015),(-0.365,0.454)]
        for i,(k,c) in enumerate([(1,INK),(0.974,GOLD),(0.915,MAIL),(0.835,SILK),(0.765,INK)]):
            plate((0,0.018*i,0),[(x*k,z*k) for x,z in shape],c,0.065,0.06,team=i==3)
        for s in (-1,1):
            line([(0,0.148,-0.38),(s*0.185,0.126,0.02),(s*0.254,0.104,0.338),(0,0.135,0.191)],0.019)
            for i in range(3):
                line([(s*0.07,0.146,0.05-i*0.063),(s*(0.22-0.024*i),0.134,0.21-i*0.073)],0.015,EDGE)
        jewel(0,0.156,0.101,0.078,0.189,ICE)
        for s in (-1,1):
            for j in range(4):
                lp.ball((s*(0.323-0.009*j),0.056,0.40-j*0.115),(0.016,0.016,0.016),EDGE)
        for z in (-0.29,0.39):
            jewel(0,0.114,z,0.022,0.041,GOLD)
    lp.group("hand_r")
    with lp.frame((-0.47,0.15,0.85),(-31,-14,0)):
        lp.cyl((0,0,0.17),0.036,0.99,MAIL)
        for z in (-0.31,-0.12,0.11,0.43,0.517):
            lp.cyl((0,0,z),0.052,0.042,GOLD)
        lp.box((0,0,0.64),(0.222,0.44,0.26),PLATE,bevel=0.033)
        for s in (-1,1):
            lp.box((0,s*0.20,0.64),(0.25,0.061,0.284),GOLD,bevel=0.016)
            lp.box((0,s*0.246,0.64),(0.236,0.064,0.245),MAIL,bevel=0.016)
            with lp.frame((s*0.112,0,0.64),(0,0,-s*90)):
                jewel(0,0,0,0.096,0.098,ICE)
        lp.cone((0,0,0.84),0.067,0.179,GOLD,verts=5)


def staff(x, color, sun=False):
    lp.group("hand_r")
    with lp.frame((x,0.155,0.842),(-7,-9,0)):
        lp.cyl((0,0,0.15),0.03,1.91,MAIL,verts=10)
        for z in (-0.76,-0.65,-0.1,0.14,0.68,0.83,0.98):
            lp.cyl((0,0,z),0.047,0.046,GOLD)
        lp.torus((0,0,1.129),0.186,0.02,GOLD,rot=(90,0,0),ring=6,seg=24)
        for i in range(8):
            with lp.frame((0,0,1.129),(0,i*45,0)):
                lp.cone((0,0,0.217),0.038,0.15 if i%2==0 else 0.091,PEARL if sun else GOLD,verts=4)
        jewel(0,0.014,1.13,0.086,0.142,color)


def elementalist():
    cloth=(0.174,0.13,0.32)
    breast(0.266,PLATE,ICE,cloth,True)
    mantle(0.28,1.2,cloth,True)
    arms(0.3,MAIL,ICE)
    mask(INK,ICE,True)
    lp.lathe((0,0,0),[(0.41,1.771),(0.437,1.806),(0.394,1.827),(0.156,1.897)],cloth,wobble=0.082,seg=32)
    lp.torus((0,0,1.788),0.426,0.012,GOLD,seg=36,ring=6)
    lp.tube([(0,0,1.813),(0,-0.015,1.98),(0.04,-0.076,2.116),(0.114,-0.23,2.222),
             (0.178,-0.41,2.174)],[0.21,0.163,0.108,0.061,0.001],cloth,seg=14)
    for z,r in [(1.866,0.21),(1.916,0.194)]:
        lp.torus((0,0,z),r,0.012,GOLD)
    jewel(0,0.216,1.918,0.042,0.076,ICE)
    lp.group("robe")
    for i in range(6):
        with lp.frame((0,0,0),(0,0,i*60)):
            jewel(0,0.382,0.229,0.026,0.067,ICE)
    lp.group("head")
    for i in range(9):
        with lp.frame((0,0,0),(0,0,40*i)):
            jewel(0,0.416,1.82,0.026,0.042,ICE if i%3==0 else GOLD)
    staff(-0.34,ICE)
    lp.group("hand_l")
    lp.ball((0.384,0.323,0.85),(0.081,0.081,0.081),ICE,ao=0)
    lp.torus((0.384,0.323,0.85),0.123,0.008,GOLD,rot=(42,14,0))


def shadow_walker():
    legs(0.143,MAIL)
    mantle(0.245,1.153,(0.29,0.098,0.35),True)
    breast(0.259,INK,VIOLET,MAIL)
    arms(0.3,MAIL,VIOLET)
    lp.group("body")
    with lp.frame((0,0.265,1.25),(5,0,0)):
        for i in range(3):
            line([(-0.23, -0.08, 1.436-1.25-i*0.026), (0,0,0.06-i*0.029),
                  (0.21,-0.08,-0.13-i*0.021)],0.017, INK if i != 1 else BRASS)
    for s in (-1,1):
        lp.group("arm_l" if s>0 else "arm_r")
        for j in range(3):
            lp.tube([(s*0.29,0,1.43-j*0.06),(s*0.42,-0.09,1.47-j*0.06),
                     (s*(0.51-j*0.025),-0.24,1.56-j*0.08)],
                    [0.073,0.055,0.002], VIOLET if j==1 else INK, seg=6,flat=0.45)
    mask((0.192,0.13,0.278),VIOLET,True)
    lp.tube([(0,0.045,1.67),(0,-0.052,1.794),(0,-0.18,1.76),(0,-0.369,1.55)],
            [0.177,0.18,0.131,0.006],(0.192,0.13,0.278))
    for s in (-1,1):
        lp.group("hand_l" if s>0 else "hand_r")
        with lp.frame((s*0.346,0.156,0.848),(13*s,0,-s*43)):
            lp.cyl((0,0,0),0.025,0.32,INK,rot=(90,0,0))
            lp.box((0,0.141,0),(0.222,0.034,0.047),GOLD,bevel=0.012)
            lp.blade((0,0.135,0),0.69,0.136,0.056,EDGE,tip=0.58,curve=s*0.203)
            lp.blade((0,0.139,0.009),0.58,0.072,0.071,VIOLET,tip=0.77,curve=s*0.145,ao=0)
        lp.group("body")
        lp.tube([(0,0.06,1.502),(s*0.176,-0.15,1.44),(s*0.21,-0.51,1.26),
                 (s*0.33,-0.89,1.39)],[0.084,0.079,0.053,0.001],SILK,team=True)


def cleric():
    breast(0.284,PEARL,FIRE,PEARL,True)
    mantle(0.317,1.316,(0.38,0.043,0.078))
    arms(0.329,PEARL,FIRE)
    mask(PEARL,FIRE)
    lp.torus((0,-0.182,1.768),0.324,0.016,GOLD,rot=(90,0,0),seg=40,ring=6)
    for i in range(-4,5):
        with lp.frame((0,-0.182,1.768),(0,i*21,0)):
            lp.cone((0,0,0.349),0.026,0.167 if i%2==0 else 0.094,GOLD,verts=4)
    for s in (-1,1):
        lp.group("body")
        for j in range(5):
            lp.blade((s*0.145,-0.21,1.375-j*0.072),0.579-j*0.035,0.158,0.068,
                     PEARL if j%2==0 else GOLD,rot=(108,s*(38+12*j),0),tip=0.69,curve=s*0.084)
    lp.group("head")
    for s in (-1,1):
        for j in range(3):
            lp.tube([(0.135*s,0.05,1.65+j*0.04),(0.198*s,0.04,1.72+j*0.04),
                     ((0.32-j*0.038)*s,-0.075,1.78+j*0.086)],
                    [0.028,0.045,0.001], PEARL if j!=1 else GOLD,seg=6)
    staff(-0.372,FIRE,True)
    lp.group("hand_l")
    with lp.frame((0.37,0.18,0.864),(0,0,-24)):
        lp.box((0,0,0),(0.281,0.128,0.386),GOLD,bevel=0.021)
        lp.box((0,0.046,0),(0.266,0.074,0.359),MAIL,bevel=0.01)
        jewel(0,0.086,0,0.071,0.139,FIRE)
