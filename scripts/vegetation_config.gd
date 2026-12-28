extends RefCounted
## Game-local, bounded category recipes. Nothing here is part of the World ZIP.
const CATEGORIES := ["Trees","Conifers","Dead trees","Palms","Grass","Rocks","Bushes","Flowering bushes","Plants","Flowers"]
const LABELS := {"Trees":"Broadleaf trees"}
# Multiple subcategories share a grid and a geometry budget. Setting 100%
# on two tree types changes the mixture, not the number of trunk locations.
const FAMILIES := {"Trees":["Trees","Conifers","Dead trees","Palms"],"Grass":["Grass"],"Rocks":["Rocks"],"Bushes":["Bushes","Flowering bushes"],"Plants & flowers":["Plants","Flowers"]}
const TREE_CATEGORIES := ["Trees","Conifers","Dead trees","Palms"]
# Grid spacing, candidate caps, and triangle budget for each shared family.
const LIMITS := {
	"Trees": [7.0, 1000, 1300000],
	"Grass": [0.40, 32000, 4200000],
	"Rocks": [5.0, 450, 250000],
	"Bushes": [4.0, 650, 250000],
	"Plants & flowers": [2.0, 900, 250000],
}
const DEFAULT_DENSITIES := {"Trees":35,"Conifers":20,"Dead trees":0,"Palms":0,"Grass":30,"Rocks":10,"Bushes":20,"Flowering bushes":0,"Plants":25,"Flowers":15}
# Nominal centre-grid spacing in metres; the shared budget may increase it.
const DEFAULT_SPACING := {"Trees":7.0,"Conifers":7.0,"Dead trees":7.0,"Palms":7.0,"Grass":0.4,"Rocks":5.0,"Bushes":4.0,"Flowering bushes":4.0,"Plants":2.0,"Flowers":2.0}
const MIN_SPACING := 0.2
const MAX_SPACING := 50.0
const OLD_CATEGORIES := ["Trees","Grass","Rocks","Bushes","Plants & flowers"]

# Only saved local preferences receive migration; live input stays strict.
# Preserve density of old families, but never silently seed special biomes.
static func migrate_saved(value: Variant) -> Dictionary:
	var result := {}
	if not value is Dictionary: return result
	for key in value:
		var r: Variant=value[key]
		if not r is Dictionary: continue
		r=r.duplicate(true)
		var old: Variant=r.get("densities")
		if old is Dictionary and old.size()==OLD_CATEGORIES.size():
			var legacy:=true
			for cat in OLD_CATEGORIES:
				if not integer(old.get(cat),0,100): legacy=false
			if legacy:
				r.densities={"Trees":old.Trees,"Conifers":old.Trees,"Dead trees":0,"Palms":0,"Grass":old.Grass,"Rocks":old.Rocks,"Bushes":old.Bushes,"Flowering bushes":old.Bushes,"Plants":old["Plants & flowers"],"Flowers":old["Plants & flowers"]}
		# R19 and R20 saved recipes lacked spacing. Migrate only the
		# exact prior shape; a partially malformed new recipe is rejected.
		if r.size()==4 and r.has("seed") and r.has("variation") and r.has("random_rotation") and r.has("densities"):
			r["spacing"]=DEFAULT_SPACING.duplicate()
		result[key]=r
	return result


static func zone_count(data: Dictionary) -> int:
	if data.has("vegetation_zones"): return data.vegetation_zones.zones.size()
	return 1 if data.has("vegetation") else 0

static func default_recipe(data: Dictionary,index: int) -> Dictionary:
	var seed_value := int(data.get("vegetation_zones",data.get("vegetation",{})).get("seed",2026))
	return {"seed":(seed_value+index*7919)%2147483648,"densities":DEFAULT_DENSITIES.duplicate(),"spacing":DEFAULT_SPACING.duplicate(),"variation":25,"random_rotation":true}

# Starter mix for new Game worlds only. Older explicit recipes, including
# empty mixes (legacy forest), retain their exact meaning.
const STARTER_DENSITIES := {"Trees":0,"Conifers":0,"Dead trees":35,"Palms":0,"Grass":60,"Rocks":0,"Bushes":0,"Flowering bushes":0,"Plants":0,"Flowers":0}

static func starter_recipe(data: Dictionary,index: int) -> Dictionary:
	var recipe:=default_recipe(data,index)
	recipe.densities=STARTER_DENSITIES.duplicate()
	return recipe

static func starter_mix(data: Dictionary) -> Dictionary:
	var result:={}
	for index in zone_count(data):
		result[str(index)]=starter_recipe(data,index)
	return result

static func integer(value: Variant,lo: int,hi: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value)==floorf(float(value)) and float(value)>=lo and float(value)<=hi

static func validated(data: Dictionary,value: Variant) -> Dictionary:
	var result := {}
	if not value is Dictionary: return result
	for i in zone_count(data):
		var key := str(i)
		if not value.has(key): continue
		var r: Variant = value[key]
		if not r is Dictionary or r.size()!=5 or not integer(r.get("seed"),0,2147483647) or not integer(r.get("variation"),0,50) or not r.get("random_rotation") is bool or not r.get("densities") is Dictionary: continue
		if r.densities.size()!=CATEGORIES.size() or not r.get("spacing") is Dictionary or r.spacing.size()!=CATEGORIES.size(): continue
		var densities := {}
		var spacing := {}
		for category in CATEGORIES:
			if not integer(r.densities.get(category),0,100): break
			var distance: Variant=r.spacing.get(category)
			if not spacing_valid(distance): break
			spacing[category]=float(distance)
			densities[category]=int(r.densities[category])
		if densities.size()!=CATEGORIES.size() or spacing.size()!=CATEGORIES.size(): continue
		result[key]={"seed":int(r.seed),"variation":int(r.variation),"random_rotation":r.random_rotation,"densities":densities,"spacing":spacing}
	return result

static func spacing_valid(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and float(value)>=MIN_SPACING and float(value)<=MAX_SPACING

# Select the finest active target in a shared family; empty/disabled
# recipes do not affect its grid or other categories.
static func family_spacing(mixes: Dictionary,categories: Array) -> float:
	var result:=MAX_SPACING
	for recipe in mixes.values():
		for category in categories:
			if int(recipe.densities[category])>0:
				result=minf(result,float(recipe.spacing[category]))
	return result

# A larger requested spacing on a finer shared grid corresponds to the
# square of the spacing ratio (points per area). Density remains a separate
# fill percentage. When the family grid is budget-limited, cap at 1.
static func effective_density(recipe: Dictionary,category: String,grid_spacing: float) -> float:
	var density:=float(recipe.densities[category])*.01
	if density<=0 or grid_spacing<=0: return density
	var ratio:=minf(1.0,grid_spacing/float(recipe.spacing[category]))
	return density*ratio*ratio
