package com.example.helloworld;

import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.startsWith;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.test.web.servlet.MockMvc;

@WebMvcTest(LlmsTxtController.class)
class LlmsTxtControllerTests {

	@Autowired
	MockMvc mvc;

	@Test
	void llmsTxtIsPlainTextUtf8() throws Exception {
		mvc.perform(get("/llms.txt"))
			.andExpect(status().isOk())
			.andExpect(header().string("Content-Type", "text/plain;charset=UTF-8"))
			.andExpect(content().string(startsWith("# Java-within-kubernetes\n")))
			.andExpect(content().string(containsString("Übersicht")));
	}

}
