#include <stdlib.h>
#include <stdio.h>
#include <getopt.h>
#include <string.h>
#include "CInterfaceRIF.h"

#include "BasicRDFGraphComparator.h"
#include <NQuadsRDF.h>

static char *premisefile = NULL;
static char *conclusionfile = NULL;
static const char* prefix_label = NULL;
static const char* prefix_iri = NULL;
static size_t prefix_label_l = 0;
static size_t prefix_iri_l = 0;
static const char* baseiri = NULL;
static bool fail_syntax = false;

static bool register_prefix(const char* optarg);
static int parse_args(int argc, char *argv[]);
static int compare_data();
static int test_fail_parsing();
static char* load_input_into_memory(const char* filepath);
static int8_t my_handler(
                const char* subject, uint8_t subject_type,
                const char* predicate,
                const char* object, const char* object_suffix,
                uint8_t object_type,
                const char* graphid, uint8_t graph_type,
		TripleStream *rif_triples);
int8_t ignore_triples(
                const char* subject, uint8_t subject_type,
                const char* predicate,
                const char* object, const char* object_suffix,
                uint8_t object_type,
                const char* graphid, uint8_t graph_type,
                void* user);

int main(int argc, char *argv[]){
	int err;
	err = parse_args(argc, argv);
	if (err != 0){
		exit(EXIT_FAILURE);
	}
	if(fail_syntax){
		err = test_fail_parsing();
	} else {
		err = compare_data();
	}
	switch(err){
		case 0 :
			exit(EXIT_SUCCESS);
		default:
			exit(EXIT_FAILURE);
	}
}

static struct option parse_options[] = {
	{"premise", required_argument, NULL, 'i'},
	{"conclusion", required_argument, NULL, 'o'},
	{"base", required_argument, NULL, 'b'},
	{"prefix", required_argument, NULL, 'p'},
	{"fail-syntax", no_argument, NULL, 's'},
        {NULL, 0, NULL, 0}
};

static int parse_args(int argc, char *argv[]){
	int err = 0;
	int c = 0;
	int option_index;
	const char* tmp;
	while(c != -1){
		c = getopt_long(argc, argv, "",
				parse_options, &option_index);
		switch(c){
			case -1: //end of arguments
				break;
			case 'i':
				premisefile = optarg;
				break;
			case 'o':
				conclusionfile = optarg;
				break;
			case 'b':
				baseiri = optarg;
				break;
			case 'p':
				if(!register_prefix(optarg)){
					err = 1;
				}
				break;
			case 's':
				fail_syntax = true;
				break;
			default:
				fprintf(stderr, "unrecognized argument\n");
				err = 1;
				break;
		}
	}
	if (premisefile == NULL){
		fprintf(stderr, "no premisepath given\n");
		err = 1;
	}
	if (conclusionfile == NULL && !fail_syntax){
		fprintf(stderr, "no conclusionpath given\n");
		err = 1;
	}
	return err;
}

static int test_fail_parsing(){
	int err;
	char* premise;
	RIFPSParser* rifparser = NULL;
	premise = load_input_into_memory(premisefile);
	if (premise == NULL) return 1;
	err = parse_rifps(premise, ignore_triples, NULL, rifparser);
	err = parse_rifps(premise, ignore_triples, NULL, rifparser);
	free_RIFPSParser(rifparser);
	free(premise);
	switch(err){
		case 0:
			fprintf(stderr, "Parsing succeeded but "
					"expected failure\n");
			return 1;
		default:
			return 0;
	}
}

static int compare_data()
{
	int err;
	bool are_same_graphs;
	char* premise;
	RIFPSParser* rifparser = NULL;
	TripleStream *rif_triples = new_TripleStream();
	TripleStream *check_triples = new_TripleStream();

	if(baseiri != NULL){
		rifparser = RIFPSParser_set_base(rifparser, baseiri);
	}
	if(prefix_label != NULL && prefix_iri != NULL){
		char *tmplabel, *tmpiri;
		tmplabel = malloc(prefix_label_l + 1);
		tmpiri = malloc(prefix_iri_l + 1);
		sprintf(tmplabel, "%.*s", prefix_label_l, prefix_label);
		strcpy(tmpiri, prefix_iri);
		rifparser = RIFPSParser_set_prefix(rifparser, tmplabel, tmpiri);
		free(tmplabel);
		free(tmpiri);
	}

	premise = load_input_into_memory(premisefile);
	if (premise == NULL) return 1;
	fprintf(stderr, "parse rifps\n");
	err = parse_rifps(premise,
			//(TripleHandler*) append_TripleStream, rif_triples,
			(TripleHandler*)my_handler, rif_triples,
			rifparser);
	free_RIFPSParser(rifparser);
	free(premise);
	if (err != 0){
		fprintf(stderr, "Failed to parse rifps file: %s\n",
				premisefile);
		return 1;
	}

	fprintf(stderr, "parse compare triples\n");
	err = nquads_parse_file(conclusionfile,
			//(TripleHandler*) append_TripleStream, check_triples);
			(TripleHandler*)my_handler, check_triples);
	if (err != 0){
		fprintf(stderr, "Failed to parse nquads file: %s\n",
				conclusionfile);
		return 1;
	}

	are_same_graphs = compare_triples(rif_triples, check_triples);
	free_TripleStream(rif_triples);
	free_TripleStream(check_triples);
	if (are_same_graphs){
		return 0;
	} else {
		fprintf(stderr, "Not the same graphs.\n");
		return 1;
	}
}

static char* load_input_into_memory(const char* filepath){
	char *ret;
	long fsize;
	FILE *f = fopen(filepath, "rb");
	if (f == NULL){
		fprintf(stderr, "Failed to open file %s\n", filepath);
		return NULL;
	}
	fseek(f, 0, SEEK_END);
	fsize = ftell(f);
	rewind(f);
	//fseek(f, 0, SEEK_SET);  /* same as rewind(f); */

	ret = malloc(fsize + 1);
	fread(ret, fsize, 1, f);
	ret[fsize] = 0;
	fclose(f);
	return ret;
}


static void fprintf_rdfterm(FILE* f, const char* value, const char* suffix, uint8_t type){
	switch(type){
		case 0:
			fprintf(f, "<%s>", value);
			break;
		case 1:
			fprintf(f, "_:%s", value);
			break;
		case 2:
			if (suffix != NULL){
				fprintf(f, "\"%s\"^^<%s>", value, suffix);
			} else {
				fprintf(f, "\"%s\"", value);
			}
			break;
		case 3:
			fprintf(f, "\"%s\"@@%s", value, suffix);
			break;
	}
}
static bool register_prefix(const char* optarg){
	const char* tmp;
	tmp = strchr(optarg, '=');
	if(tmp == NULL){
		fprintf(stderr, "prefix argument not valid"
				"(expects '='): %s\n", optarg);
		return false;
	}
	prefix_label = optarg;
	prefix_label_l = tmp - optarg;
	prefix_iri = tmp + 1;
	prefix_iri_l = strlen(prefix_iri);
	fprintf(stderr, "Found prefix %.*s: <%s>\n", prefix_label_l,
						prefix_label, prefix_iri);
	return true;
}

static int8_t my_handler(
                const char* subject, uint8_t subject_type,
                const char* predicate,
                const char* object, const char* object_suffix,
                uint8_t object_type,
                const char* graphid, uint8_t graph_type,
		TripleStream *rif_triples)
{
	fprintf_rdfterm(stderr, subject, NULL, subject_type);
	fprintf(stderr, " ");
	fprintf_rdfterm(stderr, predicate, NULL, 0);
	fprintf(stderr, " ");
	fprintf_rdfterm(stderr, object, object_suffix, object_type);
	fprintf(stderr, ".\n");
	append_TripleStream(subject, subject_type, predicate, object, object_suffix, object_type, graphid, graph_type, rif_triples);
	return 0;
}

int8_t ignore_triples(
                const char* subject, uint8_t subject_type,
                const char* predicate,
                const char* object, const char* object_suffix,
                uint8_t object_type,
                const char* graphid, uint8_t graph_type,
                void* user)
{}
