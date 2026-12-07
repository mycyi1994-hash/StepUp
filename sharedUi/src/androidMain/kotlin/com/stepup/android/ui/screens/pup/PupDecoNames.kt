package com.stepup.android.ui.screens.pup

import com.stepup.ui.res.*

/* 꾸미기 코드 → 글(기획서 22.1 · 22.2). 서버가 모르는 코드면 null — 그 칸은 코드 대신 비워 둔다 */

fun pupItemName(code: String): Int? = when (code) {
    "RUN_CAP" -> Res.string.pup_item_RUN_CAP
    "TTP_HAT" -> Res.string.pup_item_TTP_HAT
    "ROUND_GLASSES" -> Res.string.pup_item_ROUND_GLASSES
    "GOGGLE" -> Res.string.pup_item_GOGGLE
    "RUN_BANDANA" -> Res.string.pup_item_RUN_BANDANA
    "PAW_NECKLACE" -> Res.string.pup_item_PAW_NECKLACE
    "RUG" -> Res.string.pup_item_RUG
    "BANDAGE" -> Res.string.pup_item_BANDAGE
    "CHEER_FLAG" -> Res.string.pup_item_CHEER_FLAG
    "LEASH_HOOK" -> Res.string.pup_item_LEASH_HOOK
    "TOY_BASKET" -> Res.string.pup_item_TOY_BASKET
    "PAW_MAT" -> Res.string.pup_item_PAW_MAT
    "SHOE_CARE" -> Res.string.pup_item_SHOE_CARE
    "BOTTLE" -> Res.string.pup_item_BOTTLE
    "PEDOMETER" -> Res.string.pup_item_PEDOMETER
    "BATON" -> Res.string.pup_item_BATON
    "CAL" -> Res.string.pup_item_CAL
    "GRAD_FRAME" -> Res.string.pup_item_GRAD_FRAME
    "TENT" -> Res.string.pup_item_TENT
    "LEAF_PILE" -> Res.string.pup_item_LEAF_PILE
    "SWIM_RING" -> Res.string.pup_item_SWIM_RING
    "SLED" -> Res.string.pup_item_SLED
    "WATER_TABLE" -> Res.string.pup_item_WATER_TABLE
    "DOGHOUSE" -> Res.string.pup_item_DOGHOUSE
    "TTPLUSH" -> Res.string.pup_item_TTPLUSH
    "ROPE" -> Res.string.pup_item_ROPE
    "DISC" -> Res.string.pup_item_DISC
    "SQUEAK" -> Res.string.pup_item_SQUEAK
    "SCARF" -> Res.string.pup_item_SCARF
    "SANTA_HAT" -> Res.string.pup_item_SANTA_HAT
    "CROWN" -> Res.string.pup_item_CROWN
    "MEM_1K" -> Res.string.pup_mem_1k
    "MEM_5K" -> Res.string.pup_mem_5k
    "MEM_10K" -> Res.string.pup_mem_10k
    "MEM_HALF" -> Res.string.pup_mem_half
    "MEM_100K" -> Res.string.pup_mem_100k
    "TH_BASE" -> Res.string.pup_roomcolor_TH_BASE
    "TH_SKY" -> Res.string.pup_roomcolor_TH_SKY
    "TH_MINT" -> Res.string.pup_roomcolor_TH_MINT
    "TH_LEMON" -> Res.string.pup_roomcolor_TH_LEMON
    "TH_PEACH" -> Res.string.pup_roomcolor_TH_PEACH
    "TH_LAVENDER" -> Res.string.pup_roomcolor_TH_LAVENDER
    else -> pupThemeName(code)
}

fun pupThemeName(code: String): Int? = when (code) {
    "RT_BASE" -> Res.string.pup_theme_name_RT_BASE
    "RT_RIVER" -> Res.string.pup_theme_name_RT_RIVER
    "RT_FOREST" -> Res.string.pup_theme_name_RT_FOREST
    "RT_BEACH" -> Res.string.pup_theme_name_RT_BEACH
    "RT_SNOW" -> Res.string.pup_theme_name_RT_SNOW
    "RT_RACE" -> Res.string.pup_theme_name_RT_RACE
    else -> null
}

fun pupThemeDesc(code: String): Int? = when (code) {
    "RT_BASE" -> Res.string.pup_theme_desc_RT_BASE
    "RT_RIVER" -> Res.string.pup_theme_desc_RT_RIVER
    "RT_FOREST" -> Res.string.pup_theme_desc_RT_FOREST
    "RT_BEACH" -> Res.string.pup_theme_desc_RT_BEACH
    "RT_SNOW" -> Res.string.pup_theme_desc_RT_SNOW
    "RT_RACE" -> Res.string.pup_theme_desc_RT_RACE
    else -> null
}

/** 소품이 하는 일(P-24 칸 한 줄) */
fun pupDoes(code: String): Int? = when (code) {
    "RUG" -> Res.string.pup_does_RUG
    "DOGHOUSE" -> Res.string.pup_does_DOGHOUSE
    "TTPLUSH" -> Res.string.pup_does_TTPLUSH
    "ROPE" -> Res.string.pup_does_ROPE
    "DISC" -> Res.string.pup_does_DISC
    "SQUEAK" -> Res.string.pup_does_SQUEAK
    "TOY_BASKET" -> Res.string.pup_does_TOY_BASKET
    "SHOE_CARE" -> Res.string.pup_does_SHOE_CARE
    "PAW_MAT" -> Res.string.pup_does_PAW_MAT
    "LEASH_HOOK" -> Res.string.pup_does_LEASH_HOOK
    "CAL" -> Res.string.pup_does_CAL
    "BANDAGE" -> Res.string.pup_does_BANDAGE
    "CHEER_FLAG" -> Res.string.pup_does_CHEER_FLAG
    "BOTTLE" -> Res.string.pup_does_BOTTLE
    "PEDOMETER" -> Res.string.pup_does_PEDOMETER
    "BATON" -> Res.string.pup_does_BATON
    "MEM_1K" -> Res.string.pup_does_MEM_1K
    "MEM_5K" -> Res.string.pup_does_MEM_5K
    "MEM_10K" -> Res.string.pup_does_MEM_10K
    "MEM_HALF" -> Res.string.pup_does_MEM_HALF
    "MEM_100K" -> Res.string.pup_does_MEM_100K
    "GRAD_FRAME" -> Res.string.pup_does_GRAD_FRAME
    "TENT" -> Res.string.pup_does_TENT
    "LEAF_PILE" -> Res.string.pup_does_LEAF_PILE
    "SWIM_RING" -> Res.string.pup_does_SWIM_RING
    "SLED" -> Res.string.pup_does_SLED
    "WATER_TABLE" -> Res.string.pup_does_WATER_TABLE
    "CROWN" -> Res.string.pup_does_CROWN
    "SANTA_HAT" -> Res.string.pup_does_SANTA_HAT
    "RUN_CAP" -> Res.string.pup_does_RUN_CAP
    "TTP_HAT" -> Res.string.pup_does_TTP_HAT
    "ROUND_GLASSES" -> Res.string.pup_does_ROUND_GLASSES
    "GOGGLE" -> Res.string.pup_does_GOGGLE
    "SCARF" -> Res.string.pup_does_SCARF
    "RUN_BANDANA" -> Res.string.pup_does_RUN_BANDANA
    "PAW_NECKLACE" -> Res.string.pup_does_PAW_NECKLACE
    else -> null
}

fun pupColorName(code: String): Int = when (code) {
    "SKY" -> Res.string.pup_color_sky
    "MINT" -> Res.string.pup_color_mint
    "YELLOW" -> Res.string.pup_color_yellow
    "PINK" -> Res.string.pup_color_pink
    "PURPLE" -> Res.string.pup_color_purple
    else -> Res.string.pup_color_blue
}

fun pupPersonaName(code: String): Int = when (code) {
    "CALM" -> Res.string.pup_persona_CALM
    "SHY" -> Res.string.pup_persona_SHY
    "PLAYFUL" -> Res.string.pup_persona_PLAYFUL
    else -> Res.string.pup_persona_BRAVE
}

fun pupPersonaDesc(code: String): Int = when (code) {
    "CALM" -> Res.string.pup_persona_CALM_desc
    "SHY" -> Res.string.pup_persona_SHY_desc
    "PLAYFUL" -> Res.string.pup_persona_PLAYFUL_desc
    else -> Res.string.pup_persona_BRAVE_desc
}
