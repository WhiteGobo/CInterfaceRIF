#include <stdlib.h>
#include <stdio.h>
#include <getopt.h>
#include <string.h>

#include "CInterfaceRIF.h"

static int test_iterate_prefixes();
static bool test_is_example_iri(const char* label, const char* iri, void* user);

int main(int argc, char *argv[]){
	int ret = EXIT_SUCCESS;
	if(0 != test_iterate_prefixes()){
		ret = EXIT_FAILURE;
	}
	exit(ret);
}

static int test_iterate_prefixes(){
	int err = 0;
	const char* label = "ex";
	const char* iri = "http://example.org/example#";
	RIFPSParser* rifparser = NULL;
	rifparser = RIFPSParser_set_prefix(rifparser, label, iri);
	if(rifparser == NULL){
		fprintf(stderr, "RIFPSParser_set_prefix failed\n");
		return 1;
	}
	err = 0;
	RIFPSParser_iterate_over_prefixes(rifparser, test_is_example_iri, &err);
	if(err != 0){
		return 1;
	}
	return 0;
}
static bool test_is_example_iri(const char* label, const char* iri, void* user){
	int* user_i = (int*) user;
	if(0 != strcmp(label, "ex")){
		*user_i = 1;
	}
	if(0 != strcmp(iri, "http://example.org/example#")){
		*user_i = 1;
	}
	fprintf(stderr, "test is exmaple iri: %d\n", *user_i);
	return true;
}
