package com.stepup.android.ui.screens.pup

import com.stepup.android.R

/* 꾸미기 코드 → 글(기획서 22.1 · 22.2). 서버가 모르는 코드면 null — 그 칸은 코드 대신 비워 둔다 */

fun pupItemName(code: String): Int? = when (code) {
    "RUN_CAP" -> R.string.pup_item_RUN_CAP
    "TTP_HAT" -> R.string.pup_item_TTP_HAT
    "ROUND_GLASSES" -> R.string.pup_item_ROUND_GLASSES
    "GOGGLE" -> R.string.pup_item_GOGGLE
    "RUN_BANDANA" -> R.string.pup_item_RUN_BANDANA
    "PAW_NECKLACE" -> R.string.pup_item_PAW_NECKLACE
    "RUG" -> R.string.pup_item_RUG
    "BANDAGE" -> R.string.pup_item_BANDAGE
    "CHEER_FLAG" -> R.string.pup_item_CHEER_FLAG
    "LEASH_HOOK" -> R.string.pup_item_LEASH_HOOK
    "TOY_BASKET" -> R.string.pup_item_TOY_BASKET
    "PAW_MAT" -> R.string.pup_item_PAW_MAT
    "SHOE_CARE" -> R.string.pup_item_SHOE_CARE
    "BOTTLE" -> R.string.pup_item_BOTTLE
    "PEDOMETER" -> R.string.pup_item_PEDOMETER
    "BATON" -> R.string.pup_item_BATON
    "CAL" -> R.string.pup_item_CAL
    "GRAD_FRAME" -> R.string.pup_item_GRAD_FRAME
    "TENT" -> R.string.pup_item_TENT
    "LEAF_PILE" -> R.string.pup_item_LEAF_PILE
    "SWIM_RING" -> R.string.pup_item_SWIM_RING
    "SLED" -> R.string.pup_item_SLED
    "WATER_TABLE" -> R.string.pup_item_WATER_TABLE
    "DOGHOUSE" -> R.string.pup_item_DOGHOUSE
    "TTPLUSH" -> R.string.pup_item_TTPLUSH
    "ROPE" -> R.string.pup_item_ROPE
    "DISC" -> R.string.pup_item_DISC
    "SQUEAK" -> R.string.pup_item_SQUEAK
    "SCARF" -> R.string.pup_item_SCARF
    "SANTA_HAT" -> R.string.pup_item_SANTA_HAT
    "CROWN" -> R.string.pup_item_CROWN
    "MEM_1K" -> R.string.pup_mem_1k
    "MEM_5K" -> R.string.pup_mem_5k
    "MEM_10K" -> R.string.pup_mem_10k
    "MEM_HALF" -> R.string.pup_mem_half
    "MEM_100K" -> R.string.pup_mem_100k
    "TH_BASE" -> R.string.pup_roomcolor_TH_BASE
    "TH_SKY" -> R.string.pup_roomcolor_TH_SKY
    "TH_MINT" -> R.string.pup_roomcolor_TH_MINT
    "TH_LEMON" -> R.string.pup_roomcolor_TH_LEMON
    "TH_PEACH" -> R.string.pup_roomcolor_TH_PEACH
    "TH_LAVENDER" -> R.string.pup_roomcolor_TH_LAVENDER
    else -> pupThemeName(code)
}

fun pupThemeName(code: String): Int? = when (code) {
    "RT_BASE" -> R.string.pup_theme_name_RT_BASE
    "RT_RIVER" -> R.string.pup_theme_name_RT_RIVER
    "RT_FOREST" -> R.string.pup_theme_name_RT_FOREST
    "RT_BEACH" -> R.string.pup_theme_name_RT_BEACH
    "RT_SNOW" -> R.string.pup_theme_name_RT_SNOW
    "RT_RACE" -> R.string.pup_theme_name_RT_RACE
    else -> null
}

fun pupThemeDesc(code: String): Int? = when (code) {
    "RT_BASE" -> R.string.pup_theme_desc_RT_BASE
    "RT_RIVER" -> R.string.pup_theme_desc_RT_RIVER
    "RT_FOREST" -> R.string.pup_theme_desc_RT_FOREST
    "RT_BEACH" -> R.string.pup_theme_desc_RT_BEACH
    "RT_SNOW" -> R.string.pup_theme_desc_RT_SNOW
    "RT_RACE" -> R.string.pup_theme_desc_RT_RACE
    else -> null
}

/** 소품이 하는 일(P-24 칸 한 줄) */
fun pupDoes(code: String): Int? = when (code) {
    "RUG" -> R.string.pup_does_RUG
    "DOGHOUSE" -> R.string.pup_does_DOGHOUSE
    "TTPLUSH" -> R.string.pup_does_TTPLUSH
    "ROPE" -> R.string.pup_does_ROPE
    "DISC" -> R.string.pup_does_DISC
    "SQUEAK" -> R.string.pup_does_SQUEAK
    "TOY_BASKET" -> R.string.pup_does_TOY_BASKET
    "SHOE_CARE" -> R.string.pup_does_SHOE_CARE
    "PAW_MAT" -> R.string.pup_does_PAW_MAT
    "LEASH_HOOK" -> R.string.pup_does_LEASH_HOOK
    "CAL" -> R.string.pup_does_CAL
    "BANDAGE" -> R.string.pup_does_BANDAGE
    "CHEER_FLAG" -> R.string.pup_does_CHEER_FLAG
    "BOTTLE" -> R.string.pup_does_BOTTLE
    "PEDOMETER" -> R.string.pup_does_PEDOMETER
    "BATON" -> R.string.pup_does_BATON
    "MEM_1K" -> R.string.pup_does_MEM_1K
    "MEM_5K" -> R.string.pup_does_MEM_5K
    "MEM_10K" -> R.string.pup_does_MEM_10K
    "MEM_HALF" -> R.string.pup_does_MEM_HALF
    "MEM_100K" -> R.string.pup_does_MEM_100K
    "GRAD_FRAME" -> R.string.pup_does_GRAD_FRAME
    "TENT" -> R.string.pup_does_TENT
    "LEAF_PILE" -> R.string.pup_does_LEAF_PILE
    "SWIM_RING" -> R.string.pup_does_SWIM_RING
    "SLED" -> R.string.pup_does_SLED
    "WATER_TABLE" -> R.string.pup_does_WATER_TABLE
    "CROWN" -> R.string.pup_does_CROWN
    "SANTA_HAT" -> R.string.pup_does_SANTA_HAT
    "RUN_CAP" -> R.string.pup_does_RUN_CAP
    "TTP_HAT" -> R.string.pup_does_TTP_HAT
    "ROUND_GLASSES" -> R.string.pup_does_ROUND_GLASSES
    "GOGGLE" -> R.string.pup_does_GOGGLE
    "SCARF" -> R.string.pup_does_SCARF
    "RUN_BANDANA" -> R.string.pup_does_RUN_BANDANA
    "PAW_NECKLACE" -> R.string.pup_does_PAW_NECKLACE
    else -> null
}

fun pupColorName(code: String): Int = when (code) {
    "SKY" -> R.string.pup_color_sky
    "MINT" -> R.string.pup_color_mint
    "YELLOW" -> R.string.pup_color_yellow
    "PINK" -> R.string.pup_color_pink
    "PURPLE" -> R.string.pup_color_purple
    else -> R.string.pup_color_blue
}

fun pupPersonaName(code: String): Int = when (code) {
    "CALM" -> R.string.pup_persona_CALM
    "SHY" -> R.string.pup_persona_SHY
    "PLAYFUL" -> R.string.pup_persona_PLAYFUL
    else -> R.string.pup_persona_BRAVE
}

fun pupPersonaDesc(code: String): Int = when (code) {
    "CALM" -> R.string.pup_persona_CALM_desc
    "SHY" -> R.string.pup_persona_SHY_desc
    "PLAYFUL" -> R.string.pup_persona_PLAYFUL_desc
    else -> R.string.pup_persona_BRAVE_desc
}
