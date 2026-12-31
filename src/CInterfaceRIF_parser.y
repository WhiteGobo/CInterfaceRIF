/* CInterfaceRIF_parser.y
 * `https://www.w3.org/TR/2013/REC-rif-prd-20130205/#Presentation_syntax_.28Informative.29`_
 * `https://www.w3.org/TR/2013/REC-rif-dtb-20130205/#Shortcuts_for_Constants_in_RIF.27s_Presentation_Syntax`_
 */

%{
#include <stdint.h>
#include <string.h>
#include <stddef.h>
#include <stdio.h>
#include "memory.h"
#include <CIriHelper_PrefixMap.h>
#include <regex.h>
#include "CInterfaceRIF_parser.h"
#include "CInterfaceRIF_scanner.h"


typedef struct rifpsParser {
  char* baseiri;
  PrefixMap* prefixes;
} RIFPSParser;

typedef struct s_ParsingData {
	//TODO use YYABORT instead of writing err here
	int err;
	Formulalist* baseformulas;
	Document* basedocument;
	const char* baseiri;
	PrefixMap* prefixes;
} ParsingData;


void set_basedocument(yyscan_t scanner, Document* document);
void set_baseformulas(yyscan_t scanner, Formulalist* formulas);
void register_prefix(const char* prefix_name, size_t prefix_len, const char* baseiri, size_t baseiri_len);
Const* expand_curie(const char* prefix, size_t prefix_len, const char* suffix, size_t suffix_len);
char* copy_string(const char* value, size_t len);
char* expand_curie_string(const char* prefix, size_t prefix_len, const char* suffix, size_t suffix_len);
static Const* typedliteral_with_curie_type(
			const char* value, size_t value_len,
			const char* prefix, size_t prefix_len,
			const char* suffix, size_t suffix_len);



int yyerror(yyscan_t scanner, const char *s);

static char* expand_iri(yyscan_t scanner, const char* x, size_t l);

%}

/* See `https://trofi.github.io/posts/256-porting-to-pure-bison-api.html`_ */

%define api.pure full

/* additional parameter for yyparse
See also `https://westes.github.io/flex/manual/Extra-Data.html#Extra-Data`_
*/
%param {yyscan_t scanner}

/* additional parameters given to yylex */
%code requires {
    typedef void * yyscan_t;
    typedef struct s_ParsingData ParsingData;
}


%union{
  Triplestring	triplestring;
  Document* vdocument;
  DocumentData vdocument_data;
  Group* vgroup;
  Term*	vterm;
  Termlist*	vtermlist;
  Uniterm*	vuniterm;
  Atom*	vatom;
  Frame* vframe;
  FrameList* vframelist;
  Member* vmember;
  Const*	vconst;
  char*	vstring;
  Meta*	vmeta;
  Formula* vformula;
  Formulalist* vformulalist;
  Slot* vslot;
  Slotlist* vslotlist;
  Varlist* vvarlist;
  Clauselist* vclauselist;
  Clause* vclause;
  Actionlist* vactionlist;
  Action* vaction;
  Varassign* vvarassign;
  Varassignlist* vvarassignlist;
  Import* vimport;
  Importlist* vimportlist;
}



%start	statements


%token	<triplestring>	LANGED_UNICODESTRING_T SYMSPACE_TYPED_UNICODESTRING_T IRIREF_TYPED_UNICODESTRING_T CURIE_T UNICODESTRING_T LOCAL_T ANGLEBRACKIRI_T FLOAT_T INT_T VAR_T NAME_T
%token	LPAREN RPAREN LBRACKET RBRACKET COLON ARROW_T
%token	LPARENASTERIX RPARENASTERIX
%token	HASH_T DOUBLEHASH_T EQUAL_T AT_T LIST_T
%token	GROUP_T DOCUMENT_T FORALL_T SUCHTHAT_T EXISTS_T
%token	ASSERT_T RETRACT_T MODIFY_T EXECUTE_T BASE_T PREFIX_T IMPORT_T
%token	IF_T THEN_T HORN_IMPLIES_T DO_T NEW_T AND_T OR_T NOT_T EXTERNAL_T

%type	<vdocument>	document
%type	<vdocument_data>	document_data
%type	<vgroup>	group group_undescribed
%type	<vclauselist>	clauselist
%type	<vclause>	clause clause_undescribed actionblock
%type	<vterm>	term term_undescribed gterm gterm_undescribed
%type	<vtermlist>	termlist gtermlist
%type	<vuniterm>	uniterm guniterm
%type	<vformula>	undescribed_formula formula
%type	<vformula>	atomic atomic_undescribed
%type	<vconst>	const
%type	<vstring>	metaid
%type	<vmeta>	irimeta
%type	<vformulalist>	formulalist atomiclist
%type	<vslot>	slot
%type	<vslotlist>	slotlist
%type	<vvarlist>	varlist
%type	<vatom>	atom
%type	<vframe>	frame
%type	<vframelist>	framelist
%type	<vmember>	member
%type	<vaction>	action
%type	<vactionlist>	actionlist
%type	<vvarassign>	varassign
%type	<vvarassignlist>	varassignlist
%type	<vimport>	import import_undescribed
%type	<vimportlist>	importlist


%%

statements:
	/* empty */
	| document {set_basedocument(scanner, $1);}
	| formulalist {set_baseformulas(scanner, $1);}
	;

document:
	DOCUMENT_T LPAREN prefixlist document_data RPAREN {
		$$ = Document_new($4.directives, $4.group);
	};

document_data:
	/* empty */ {$$.directives = NULL; $$.group = NULL;}
	| group_undescribed {$$.directives = NULL; $$.group = $1;}
	| irimeta group_undescribed {
		$$.directives = NULL;
		$$.group = $2;
		Group_add_meta($$.group, $1);
	}
	| irimeta import_undescribed document_data {
		Import_add_meta($2, $1);
		$$.directives = Importlist_insert($3.directives, $2);
		$$.group = $3.group;
	}
	| import_undescribed document_data {
		$$.directives = Importlist_insert($2.directives, $1);
		$$.group = $2.group;
	};


prefixlist:
	/* empty */
	| prefix prefixlist
	;

prefix:
	PREFIX_T LPAREN NAME_T ANGLEBRACKIRI_T RPAREN {
		register_prefix($3.first, $3.len_first, $4.first, $4.len_first);
	};

importlist:
	/* empty */ { $$ = NULL; }
	| import importlist {$$=Importlist_insert($2, $1);}
	;

import:
	import_undescribed {
		$$ = $1;
	}
	| irimeta import_undescribed {
		Import_add_meta($2, $1);
		$$ = $2;
	};

import_undescribed:
	IMPORT_T LPAREN ANGLEBRACKIRI_T RPAREN {
		$$=Import_new(expand_iri(scanner, $3.first, $3.len_first), NULL);
	}
	| IMPORT_T LPAREN ANGLEBRACKIRI_T ANGLEBRACKIRI_T RPAREN {
		$$=Import_new(
			expand_iri(scanner, $3.first, $3.len_first),
			expand_iri(scanner, $4.first, $4.len_first));
	};

group_undescribed:
	GROUP_T LPAREN clauselist RPAREN {$$ = Group_new($3);};
group:
	irimeta GROUP_T LPAREN clauselist RPAREN {
		$$ = Group_new($4);
		Group_add_meta($$, $1);
	}
	| GROUP_T LPAREN clauselist RPAREN {$$ = Group_new($3);}
	;

clauselist:
	/* empty */ { $$ = NULL; }
	| clause clauselist {$$ = Clauselist_insert($2, $1);}
	;

actionblock:
	atom {$$ = Clause_from_atom($1);}
	| frame {$$ = Clause_from_frame($1);}
	/* | AND_T LPAREN atom_frame_list RPAREN
	*/
	| DO_T LPAREN varassignlist action actionlist RPAREN {
		//$5 = Actionlist_insert($5, $4);
		$$ = Clause_new_do($3, Actionlist_insert($5, $4));
	}
	;

clause:
	clause_undescribed {
		$$ = $1;
	}
	| irimeta clause_undescribed {
		Clause_add_meta($2, $1);
		$$ = $2;
	};

clause_undescribed:
	group {$$ = Group_to_Clause($1);}
	| FORALL_T varlist SUCHTHAT_T formula formulalist LPAREN clause RPAREN {
		//$5 = Formulalist_insert($5, $4);
		$$ = Clause_new_forall($2, Formulalist_insert($5, $4), $7);
	}
	| FORALL_T varlist LPAREN clause RPAREN {
		$$ = Clause_new_forall($2, NULL, $4);
	}
	| IF_T formula THEN_T actionblock {
		$$ = Clause_new_prd_implies($2, $4);
	}
	| atomic HORN_IMPLIES_T formula {
		$$ = Clause_new_horn_implies($1, $3);
	}
	| AND_T LPAREN atomiclist RPAREN HORN_IMPLIES_T formula {
		$$ = Clause_new_horn_implies(Formula_new_and($3), $6);
	}
	| actionblock {$$ = $1;}
	;

atomiclist:
	/* empty */ {$$=NULL;}
	| atomic atomiclist {$$ = Formulalist_insert($2, $1);}
	;

atomic:
	atomic_undescribed {
		$$ = $1;
	}
	| irimeta atomic_undescribed {
		Formula_add_meta($2, $1);
		$$ = $2;
	};

atomic_undescribed:
	atom {$$ = Formula_from_atom($1);}
	| frame {$$ = Formula_from_frame($1);}
	//term LPAREN termlist RPAREN {
	//	$$ = Formula_from_atom(Atom_new($1, $3));
	//}
	//| term LBRACKET slot slotlist RBRACKET {
	//	//$4 = Slotlist_insert($4, $3);
	//	$$ = Formula_new_frame($1, Slotlist_insert($4, $3));
	//}
	| term HASH_T term {
		$$ = Formula_new_member($1, $3);
	}
	| term DOUBLEHASH_T term {
		$$ = Formula_new_subclass($1, $3);
	}
	| term EQUAL_T term {
		$$ = Formula_new_equal($1, $3);
	}

varassignlist:
	/* empty */ {$$ = NULL;}
	| varassign varassignlist {$$ = Varassignlist_insert($2, $1);}
	;

varassign:
	LPAREN VAR_T NEW_T RPAREN {
		$$ = Varassign_new_create($2.first, $2.len_first);
	}
	| LPAREN VAR_T frame RPAREN {
		$$ = Varassign_new_retrieve($2.first, $2.len_first, $3);
	}
	;

actionlist:
	/* empty */ {$$ = NULL;}
	| action actionlist {$$ = Actionlist_insert($2, $1);}
	;

action:
	ASSERT_T LPAREN atom RPAREN {$$ = Action_new_assert_atom($3);}
	| ASSERT_T LPAREN frame RPAREN {$$ = Action_new_assert_frame($3);}
	| ASSERT_T LPAREN member RPAREN {$$ = Action_new_assert_member($3);}
	| RETRACT_T LPAREN atom RPAREN {$$ = Action_new_retract_atom($3);}
	| RETRACT_T LPAREN frame RPAREN {$$ = Action_new_retract_frame($3);}
	| RETRACT_T LPAREN term RPAREN {$$ = Action_new_retract_object($3);}
	| RETRACT_T LPAREN term term RPAREN {
		$$ = Action_new_retract_object_property($3, $4);
	}
	| MODIFY_T LPAREN frame RPAREN {$$ = Action_new_modify_frame($3);}
	| EXECUTE_T LPAREN atom RPAREN {$$ = Action_new_execute_atom($3);}
	;
	  

formulalist:
	/* empty */ {$$ = NULL;}
	| formula formulalist {$$ = Formulalist_insert($2, $1);}
	;

formula:
	undescribed_formula {$$ = $1;}
	| irimeta undescribed_formula {
		Formula_add_meta($2, $1);
		$$ = $2;
	};

undescribed_formula:
	EXISTS_T varlist LPAREN formula RPAREN {
		$$ = Formula_new_exists($2, $4);
	}
	| atomic_undescribed {$$ = $1;}
/*
	| term LPAREN termlist RPAREN {
		$$ = Formula_from_atom(Atom_new($1, $3));
	}
	| term LBRACKET slot slotlist RBRACKET {
		$4 = Slotlist_insert($4, $3);
		$$ = Formula_new_frame($1, $4);
	}
	| term HASH_T term {
		$$ = Formula_new_member($1, $3);
	}
	| term DOUBLEHASH_T term {
		$$ = Formula_new_subclass($1, $3);
	}
	| term EQUAL_T term {
		$$ = Formula_new_equal($1, $3);
	}
*/
	| NOT_T LPAREN formula RPAREN {
		$$ = Formula_new_ineg($3);
	}
	| AND_T LPAREN formulalist RPAREN {
		$$ = Formula_new_and($3);
	}
	| OR_T LPAREN formulalist RPAREN {
		$$ = Formula_new_or($3);
	}
	| EXTERNAL_T LPAREN uniterm RPAREN {
		$$ = Formula_new_external(Uniterm_to_Atom($3));
	}
	;

atom:
	uniterm {$$ = Uniterm_to_Atom($1);}
	| irimeta uniterm {$$ = Uniterm_to_Atom($2);}
	;

varlist:
	/* empty */ {$$ = NULL;}
	| VAR_T varlist {
		$$ = Varlist_insert($2, Var_new($1.first, $1.len_first));
	}
	;

frame:
	term LBRACKET slotlist RBRACKET {
		$$ = Frame_new($1, $3);
	};


member:
	term HASH_T term {
		$$ = Member_new($1, $3);
	};

slotlist:
	/* empty */ {$$ = NULL;}
	| slot slotlist {$$ = Slotlist_insert($2, $1);}
	;
slot:
	term ARROW_T term {$$ = Slot_new($1, $3);}
	;

termlist:
	/* empty */ {$$ = NULL;}
	| term termlist {$$ = Termlist_insert($2, $1);}
	;

term:
	term_undescribed {$$ = $1;}
	| irimeta term_undescribed {
    		Term_add_meta($2, $1);
    		$$ = $2;
    	}
    	;

term_undescribed:
	const {$$ = Const_to_Term($1);}
	| LIST_T LPAREN gtermlist RPAREN {$$ = Term_new_list($3);}
	| VAR_T {$$ = Term_new_var($1.first, $1.len_first);}
	| EXTERNAL_T LPAREN uniterm RPAREN {
		$$ = Term_new_external(Uniterm_to_Expr($3));
	}
	;

gterm:
	irimeta gterm_undescribed {
    		Term_add_meta($2, $1);
    		$$ = $2;
    	}
	| gterm_undescribed {$$ = $1;}
    	;

gterm_undescribed:
	const {$$ = Const_to_Term($1);}
	| LIST_T LPAREN gtermlist RPAREN {$$ = Term_new_list($3);}
	| EXTERNAL_T LPAREN guniterm RPAREN {
		$$ = Term_new_external(Uniterm_to_Expr($3));
	}
	;

gtermlist:
	/* empty */ {$$ = NULL;}
	| gterm gtermlist {$$ = Termlist_insert($2, $1);}
	;

const:
	ANGLEBRACKIRI_T {$$ = Const_new_IRI($1.first, $1.len_first);}
	| CURIE_T {
		$$ = expand_curie($1.first, $1.len_first,
					$1.second, $1.len_second);
		if ($$ == NULL){yyerror(scanner, "Unknown prefix");}
	}
	| LANGED_UNICODESTRING_T {$$ = Const_new_LangLiteral($1.first, $1.len_first, $1.second, $1.len_second);}
	| IRIREF_TYPED_UNICODESTRING_T {$$ = Const_new_TypedLiteral($1.first, $1.len_first, $1.second, $1.len_second);}
	| SYMSPACE_TYPED_UNICODESTRING_T {
		$$ = typedliteral_with_curie_type(
			$1.first, $1.len_first,
			$1.second, $1.len_second, $1.third, $1.len_third);
		if ($$ == NULL){yyerror(scanner, "Unknown prefix");}
		//$$ = Const_new_TypedLiteral($1.first, $1.len_first, $1.second, $1.len_second);
	}
	| UNICODESTRING_T {
		$$ = Const_new_Literal($1.first, $1.len_first);
	}
	| LOCAL_T {$$ = Const_new_local($1.first, $1.len_first);}
	| FLOAT_T {$$ = Const_new_float($1.first, $1.len_first);}
	| INT_T {$$ = Const_new_int($1.first, $1.len_first);}
	;

uniterm:
	const LPAREN termlist RPAREN {
		$$ = Uniterm_new($1, $3);
	};
guniterm:
	const LPAREN gtermlist RPAREN {
		$$ = Uniterm_new($1, $3);
	};

metaid:
	ANGLEBRACKIRI_T {$$ = copy_string($1.first, $1.len_first);}
	| CURIE_T {
		$$ = expand_curie_string($1.first, $1.len_first,
					$1.second, $1.len_second);
		if ($$ == NULL){yyerror(scanner, "Unknown prefix");}
	}
	;

framelist:
	/* empty */
	| frame framelist {$$=FrameList_insert($2, $1);}
	;

irimeta:
	LPARENASTERIX RPARENASTERIX {$$=NULL;}
	| LPARENASTERIX metaid RPARENASTERIX {
		$$ = Meta_new($2, NULL);
	}
	| LPARENASTERIX frame RPARENASTERIX {
		$$ = Meta_new(NULL, $2);
	}
	| LPARENASTERIX metaid frame RPARENASTERIX {
		$$ = Meta_new($2, $3);
	}
	| LPARENASTERIX AND_T framelist RPARENASTERIX {
		$$ = Meta_new_list(NULL, $3);
	}
	| LPARENASTERIX metaid AND_T framelist RPARENASTERIX {
		$$ = Meta_new_list($2, $4);
	}
	;

%%

#include "to_rdf.h"
#include "CInterfaceRIF.h"

#define _RIF_ "http://www.w3.org/2007/rif#"

static RIFPSParser* config;

static PrefixMap* prefix_map = NULL;

static char* cpy_string(const char* x);

void set_basedocument(yyscan_t scanner, Document* document){
	ParsingData* data = yyget_extra(scanner);
	data->basedocument = document;
}
void set_baseformulas(yyscan_t scanner, Formulalist* formulas){
	ParsingData* data = yyget_extra(scanner);
	data->baseformulas = formulas;
}


static ParsingData ParsingData_new(RIFPSParser* config){
	ParsingData data = {
		.err = 0,
		.baseformulas = NULL,
		.basedocument = NULL,
		.baseiri = NULL,
		.prefixes = NULL,
	};

	prefix_map = NULL;
	if(config != NULL){
		prefix_map = config->prefixes;
		data.baseiri = config->baseiri;
	}
	if(prefix_map == NULL){
		prefix_map = PrefixMap_new();
		PrefixMap_set_prefix(prefix_map,
				"rif", sizeof("rif")-1, _RIF_, sizeof(_RIF_)-1);
	}
	return data;
}


int64_t parse_rifps(const char *input, TripleHandler hook, void* hook_data, RIFPSParser* config)
{
	if (hook == NULL) return 1;
	yyscan_t scanner;
	int err;
	FILE* myfile;

	ParsingData data = ParsingData_new(config);
	myfile = fmemopen((void*) input, strlen(input), "r");
	if (myfile == NULL){
		return 1;
	}

	yylex_init(&scanner);
	yyset_extra(&data, scanner);
	yyset_in(myfile, scanner);
	yyset_out(stderr, scanner);

	err = yyparse(scanner);

	fclose(myfile);
	if(err == 0){
		err = data.err;
	}
	if (err == 0){
		if (data.basedocument != NULL){
			Document_send(data.basedocument, hook, hook_data);
		} else {
			for(Formulalist* x=data.baseformulas;
						x!=NULL; x=x->rest)
			{
				Formula_send(x->first, hook, hook_data);
			}
		}
	}
	free_Document(data.basedocument);
	free_Formulalist(data.baseformulas);

	if(config != NULL){
		prefix_map = config->prefixes;
	} else {
		free_PrefixMap(prefix_map);
	}
	prefix_map = NULL;

	yylex_destroy(scanner);
	return err;
}


void register_prefix(const char* prefix_name, size_t prefix_len,
			const char* baseiri, size_t baseiri_len)
{
	int _err = PrefixMap_set_prefix(prefix_map,
					prefix_name, prefix_len,
					baseiri, baseiri_len);
}

static bool check_for_scheme(const char* x, size_t l){
	for(size_t i=0; i<l; i++){
		switch(x[i]){
			case ':':
				return true;
		}
	}
	return false;
}

static char* expand_iri(yyscan_t scanner, const char* x, size_t l){
	ParsingData* data = yyget_extra(scanner);
	const char* baseiri = data->baseiri;
	char* ret;
	int ll;
	if(x == NULL) return NULL;
	if(baseiri != NULL){
		if(!check_for_scheme(x, l)){
			ll = l;
			ret = malloc(strlen(baseiri) + l + 1);
			if(ret == NULL) return NULL;
			sprintf(ret, "%s%.*s", baseiri, ll, x);
			return ret;
		}
	}
	ret = malloc(l + 1);
	if(ret == NULL) return NULL;
	memcpy(ret, x, l);
	ret[l] = '\0';
	return ret;
}

static Const* typedliteral_with_curie_type(
			const char* value, size_t value_len,
			const char* prefix, size_t prefix_len,
			const char* suffix, size_t suffix_len)
{
	Const* ret = NULL;
	char* tmp = PrefixMap_expand(prefix_map,
					prefix, prefix_len,
					suffix, suffix_len);
	if(tmp == NULL){
		return NULL;
	}
	ret = Const_new_TypedLiteral(value, value_len, tmp, strlen(tmp));
	free(tmp);
	return ret;
}

char* copy_string(const char* value, size_t len){
	char* ret = malloc(len + 1);
	if(ret == NULL){
		return NULL;
	}
	memcpy(ret, value, len);
	ret[len] = '\0';
	return ret;
}

char* expand_curie_string(const char* prefix, size_t prefix_len, const char* suffix, size_t suffix_len)
{
	return PrefixMap_expand(prefix_map,
					prefix, prefix_len,
					suffix, suffix_len);
}

Const* expand_curie(const char* prefix, size_t prefix_len,
			const char* suffix, size_t suffix_len)
{
	Const* ret = NULL;
	char* tmp = PrefixMap_expand(prefix_map,
					prefix, prefix_len,
					suffix, suffix_len);
	if (tmp == NULL){
		return NULL;
	}
	ret = Const_new_IRI(tmp, strlen(tmp));
	free(tmp);
	return ret;
}


RIFPSParser* RIFPSParser_new(){
	RIFPSParser* ret = malloc(sizeof(RIFPSParser));
	ret->baseiri = NULL;
	ret->prefixes = PrefixMap_new();
	PrefixMap_set_prefix_a(ret->prefixes, "rif", _RIF_);
	return ret;
}

RIFPSParser* RIFPSParser_set_prefix(RIFPSParser* x, const char* label, const char* iri)
{
	int err = 0;
	if(x == NULL){
		x = RIFPSParser_new();
		if (x == NULL){
			return NULL;
		}
	}
	if (x->prefixes == NULL){
		x->prefixes = PrefixMap_new();
		PrefixMap_set_prefix(x->prefixes,
				"rif", sizeof("rif"), _RIF_, sizeof(_RIF_));
	}
	err = PrefixMap_set_prefix_a(x->prefixes, label, iri);
	return x;
}

RIFPSParser* RIFPSParser_set_base(RIFPSParser* x, const char* base){
	if(x == NULL){
		x = RIFPSParser_new();
		if(x == NULL) return NULL;
	}
	if(base != NULL){
		x->baseiri = malloc(strlen(base) + 1);
		strcpy(x->baseiri, base);
	} else {
		x->baseiri = NULL;
	}
	return x;
}

void free_RIFPSParser(RIFPSParser* config){
	if(config == NULL) return;
	free(config->baseiri);
	free_PrefixMap(config->prefixes);
	free(config);
}


static char* cpy_string(const char* x){
	char* ret;
	if(x == NULL) return NULL;
	ret = malloc(strlen(x) + 1);
	if(ret == NULL) return NULL;
	strcpy(ret, x);
	return ret;
}

bool RIFPSParser_iterate_over_prefixes(RIFPSParser* x, bool (*iter_function)(const char*, const char*, void*), void* user)
{
	if(x == NULL) return true;
	return PrefixMap_iterate(x->prefixes, iter_function, user);
}


int yyerror(yyscan_t scanner, const char *s)
{
	//TODO set YY_EXTRA_TYPE to ParsingData*
	ParsingData* data = yyget_extra(scanner);
	int lineno = yyget_lineno(scanner);
	char *text = yyget_text(scanner);
	data->err = 1;
	fprintf(stderr, "ERROR at symbol %s on line %d with \"%s\"\n",
			text, lineno, s);
	return 1;
}
