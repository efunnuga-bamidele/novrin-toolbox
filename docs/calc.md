# Calc, the second tool in Novrin Toolbox

A calculator that knows units, and three small helpers for electricity: voltage drop, cable size and loads. For somebody who is not technical: plain words, the formula in sight, and no answer rather than a wrong one.

Not in this version: complex numbers, money, dates, plotting, short-circuit and earth-fault checks, harmonics, unbalanced three-phase circuits, cables in parallel, motor starting currents, Windows, Linux, Android and web.

## Safety rules

These come before every feature.

1. **No answer rather than a wrong or doubtful one.** A line that can be read in two ways is refused, with both ways written out.
2. **Every electrical answer leans to the safe side.** Where a value is not known, the worse one is taken. Drops, currents and energy are rounded up, never down, also in the steps shown.
3. **A voltage-drop answer never looks like permission.** Whether a cable gets too hot depends on tables of each country that are protected and that Calc does not have. Until the user typed the allowed current of a size, the answer says "not checked".
4. **Calc's own rough heat guard can only make a cable bigger.** It never says that a cable is good.
5. **An answer belongs to what is in the fields now.** When a field cannot be read, the answer goes away; an old one never stays.
6. Every electrical answer shows its formula, its assumptions, and this sentence: *This is an estimate. A qualified electrician and the local rules decide.*

## Calculator

### Numbers
Fractions of whole numbers of any length, so `0.1 + 0.2` is `0.3` and `1/3 * 3` is `1`. Only π, roots that do not come out even, and functions such as `sin` use ordinary floating point (about 15 digits). An answer that is not shown in full has `≈` before it and 10 digits. Calc keeps count of how far off such a number can be. When nothing certain is left, as in `sqrt(2)^2 - 2`, it says so and shows neither 0 nor a leftover.

A point is always the decimal sign. A comma is taken when it can only mean one thing: `12,5`, `0,125`, `1,234.5`, `1,234,567`. `1,500` could be 1.5 or 1500 and is refused.

### Lines
`+ - * / ^ ( )`, also `× · ÷ − ² ³`, `%`, `pi`, `sqrt abs round ln log exp sin cos tan asin acos atan`, and `to`, `in` or `->` for a conversion at the end.

A unit belongs to the number before it: `12.5 kW / 230 V` is `(12.5 kW) / (230 V)`. Refused as unclear, each with what to write instead:

- `1/2 in` (half an inch, or 1 per 2 inches?), also with `-1/2 in`, `(1+2)/4 m`, `pi/4 m`
- `230 V^2` ((230 V)², or 230 times V²?); only lengths and times are taken as typed: `5 m^2`, `9.81 m/s^2`
- `2:30` (a time, or a division?)
- `6/2(1+2)`, `W/m K`, `5 ft in`, `200 + 10%`, `200 + 10%/2`

### Units
Each unit is an exact fraction of the base units metre, kilogram, second, ampere and kelvin, plus three that keep apart what plain dimensions confuse:

- **Angle** (base: degree). `sin(30)` is refused; `sin(30°)` is `0.5`. `50 Hz to rpm` is refused, because Hz does not say what goes round. Where a length or a mass is involved, an angle counts as radians: `20 N·m * 1500 rpm` is 3.14 kW.
- **Apparent power.** VA is not W. `5 kVA to kW` is refused and asks for a power factor: `5 kVA * 0.9 pf` is 4.5 kW. For a current or a voltage this difference is dropped: `5 kVA / 230 V` is in A. A power factor (`pf`) is above 0 and at most 1, and has to go in the right way: `5 kW / (230 V * 0.9 pf)` is a current, while `5 kW * 0.9 pf / 230 V` and `5 kVA * 0.9 pf / 230 V` would be too small and are refused.
- **Temperature points.** `20 °C` is a point on a scale, 5 K is a difference. Two points can be subtracted; adding or multiplying them is refused. `300 K to °C` is a point; a sum or a multiple of kelvins is a difference and stays in K.

Capital letters count (`mW`, `MW`). A wrong capital is forgiven when only one unit can be meant (`kw`, `kwh`); otherwise Calc asks. M is never taken for m, nor P for p, where that would turn a million into a thousandth: `5 ML` is refused. `gal`, `ton` and `cal` have more than one meaning and are refused with the names to use. `hp` is 745.69987… W, `PS` 735.49875 W.

`W / V` gives A for DC. For AC the power factor belongs below the line too, and √3 for three phases. The line says so. Brackets and powers can be 15 deep.

### Fields
Every field on the electrical pages takes a number or a small calculation. More is refused there, since nobody sees how it was read:

- `1.500` and `2.225 W`, which are 1.5 and 2.225 here and 1500 and 2225 in many countries; `0.125` and `1.525 kW` are clear
- `24/7`, `400/230` or `8 h/day`, which are not meant as divisions
- a load current worked out by hand from a power, `3 kW / 230 V`: it misses the power factor, √3 and the voltage lost on the way. Calc asks for the power itself
- `3x16 A` as a fuse, limit or load, and `3x400 V` as a voltage: they mean 16 A in each line and 400 V, not 48 A and 1200 V. Voltage, fuse and allowed current take one number and nothing to work out

### History
The last 200 lines and answers, on this Mac only. A click puts a line back, a button copies the answer. A copy goes to the clipboard like any other, so Clip keeps it.

## Voltage drop

### Resistance of a conductor

    R′ = ρ₂₀ · (1 + α · (t − 20)) / A · k        Ω per metre, one conductor

| | copper | aluminium |
|---|---|---|
| ρ₂₀, Ω·mm²/m | 0.0206 | 0.0325 |
| α, per °C | 0.00393 | 0.00403 |

Pure copper has 0.01724. A real cable has more resistance than that over its *nominal* size, because standards limit the resistance per kilometre, not the area. The values here are chosen so that the result is never below the highest resistance a standard allows for solid, stranded, flexible and tinned copper, and for stranded aluminium: the largest products of resistance and size are 20.55 (tinned flexible copper, 1.5 mm²) and 32.05 (aluminium, 50 mm²) Ω·mm²/km. For ordinary solid copper that is up to about 13 % more than the limit.

t is the temperature of the conductor, not of the air: 70 °C is the usual limit of PVC cable, 90 °C of XLPE. The field takes 20 to 120 °C and starts at 70.

k is 1 for DC. For AC it is the skin and proximity effect, by the usual formula, taken at 60 Hz with conductors that touch:

    x⁴ = (8π · 60 · 10⁻⁷ / r)²          r: resistance of pure metal at t, Ω per metre
    y  = x⁴ / (192 + 0.8 x⁴)
    k  = 1 + y + y · 0.7225 · (0.312 · 0.7225 + 1.18 / (y + 0.27))

It is 1.00 for house cables, about 1.06 at 240 mm² and 1.3 at 630 mm².

### Reactance
Per conductor, for 50 and 60 Hz: **0.12 Ω/km** for one cable with all conductors, **0.25 Ω/km** for separate wires in a pipe, or up to about one diameter apart. Wires further apart have more, and Calc says so.

### Drop
L is the length one way, U the voltage at the start (between lines for three-phase), φ the angle of the power factor, always taken as lagging.

| | R | X | m |
|---|---|---|---|
| DC | 2·L·R′ | 0 | 1 |
| one phase | 2·L·R′ | 2·L·X′ | 1 |
| three phases | L·R′ | L·X′ | √3 |

With a current I:

    a = m · I · (R·cos φ + X·sin φ)
    b = m · I · (X·cos φ − R·sin φ)
    drop = a + U − √(U² − b²)

Books usually stop at `a`. The rest is small and always adds.

With a power P (or P = S · cos φ from VA), the current is not P/U: when the voltage falls, most modern devices take more current. V, the voltage at the end, is the higher solution of

    V⁴ + (2·(P·R + Q·X) − U²)·V² + (P² + Q²)·(R² + X²) = 0,   Q = P·tan φ

and I = P / (m · V · cos φ), drop = U − V. No solution means the cable cannot carry that power at all, and Calc says so.

**Power factor unknown?** The field may stay empty. Then the worst value between 0.8 and 1 is used: 0.8 for a power, the one with the largest drop for a current.

Horsepower is refused as a load: it is what a motor gives, not what it takes.

Assumed: a steady current, the same in all three phases; the whole load at the end of the cable; copper or aluminium of the full size; good joints. Drop in the supply before this cable comes on top.

## Cable size

Sizes: 0.5 to 630 mm² (aluminium from 10), or AWG 18 to 1000 kcmil (aluminium from 8 AWG). AWG area: π/4 · (0.127 mm · 92^((36−n)/39))²; 1 kcmil = 0.506707… mm².

The drop is worked out for every size as above. The answer is the smallest size that

1. keeps the drop at or below the percentage the user allows (starts at 3 %), and
2. carries the current: if the user typed the allowed current of that size, it must be at least the fuse, or the load current when no fuse was typed. If not, the rough heat guard has to pass, and no thicker size may be too small by the user's own number.

A fuse smaller than the load current is an error, since it would switch off.

The allowed current is typed per size, from the cable maker or the local rules, for the way this cable is laid. A typed value more than 3.5 times the rough heat guard (6 times below 1 mm²) is taken for a slip, such as 270 for 27, and refused. Such a value counts only for the same kind of circuit, metal, laying and temperature it was typed for. Without one, the answer says "not checked for heat".

**Rough heat guard.** From the heat balance of a round wire, the current for the same warming grows with about the 0.625th power of the area. With factors chosen to stay below usual published values for cables in insulated walls:

    copper:     8.25 A · (A / 1 mm²)^0.625, and ^1.8 below 1 mm²
    aluminium:  0.75 times that

It is not an allowed current. Heat, bundles of cables and thick insulation bring the real one lower still. When the fuse, or the load current without one, is above the guard and nothing was typed, the size is passed over; on the voltage drop page a warning appears.

Not checked, and said so: short circuits, how fast the fuse acts, smallest sizes that local rules ask for.

## Loads

For each device: power P (W), quantity n, hours a day h **at full power**, and demand factor d, the part that runs at the busiest moment.

    connected power = Σ n·P
    peak power      = the larger of Σ n·P·d and the largest single P
    energy a day    = Σ n·P·h
    current         = peak / U            DC
                    = peak / (U·cos φ)    one phase
                    = peak / (√3·U·cos φ) three phases, evenly spread

One device can always run alone at full power, so the peak is never below the largest one. The demand factor does not make the energy smaller. An empty power factor counts as 0.8. Starting currents of motors are not included. One line that cannot be read hides all totals, so that a total never misses a device without saying so.

## Sources and rights

Constants and formulas are facts of physics and are written in own words. No table of a standard is copied, neither resistances nor allowed currents.

- Copper 0.017241 Ω·mm²/m and 0.00393 per °C: Copper Development Association, NBS Handbook 100.
- Aluminium 0.028264 Ω·mm²/m: the usual value for 61 % IACS; 0.00403 per °C: see the next line.
- Highest allowed resistances, to choose ρ₂₀: extract of IEC 60228 at mycableengineering.com (checked 28 December 2026).
- Skin and proximity effect: the formula of IEC 60287-1-1 as given by myelectrical.com and elek.com.
- 3 % for lighting and 5 % for the rest are common advice in many countries, not a law everywhere.
- Reactance and heat guard are Calc's own cautious choices, from the formula for parallel wires and the heat balance. The guard was compared with commonly published values from memory, not with an official table.

## Parts and data

`CalcCore` (no window, tested) and `CalcPage` and friends in the app. Everything is in `Calc/calc.json` in Toolbox's folder, next to `Clip`, which Calc never touches. A damaged file is kept aside and a new one started; a file that cannot be read is never overwritten.

Debug builds: `NOVRIN_DEMO=1`, `NOVRIN_SNAPSHOT=out.png` and `NOVRIN_SELFTEST=<empty folder>` use a temporary folder and a clipboard of their own, and set no global shortcut.
