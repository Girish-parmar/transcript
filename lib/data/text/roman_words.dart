/// Hindi words whose usual Roman spelling does not follow the rules in
/// roman.dart. Nasal vowels are written with ं.
const hindiWords = '''
में=mein मैं=main यह=yeh वह=woh वो=woh वोह=woh ये=ye हूं=hoon हू=hoon मां=maa ना=na
नहीं=nahi शहर=shehar ज्यादा=zyada जादा=zyada ज्यादातर=zyadatar बहन=behen हम=hum
हमने=humne हमको=humko हमसे=humse हममें=hummein नीचे=neeche दीजिए=dijiye दीजिये=dijiye
कीजिए=kijiye कीजिये=kijiye लीजिए=lijiye लीजिये=lijiye छह=chhe छः=chhe छे=chhe
गांव=gaon गांवों=gaonon चाय=chai विवाद=vivad युवा=yuva सेवा=seva सेवाएं=sevayein
परिवार=parivar परिवारों=parivaron वास्तव=vastav वास्तविक=vastavik महंगा=mehnga
महंगी=mehngi महंगे=mehnge महत्व=mahatva महत्वपूर्ण=mahatvapurn तत्व=tatva
सिंह=Singh संस्कृत=Sanskrit हिंदी=Hindi हिन्दी=Hindi भारत=Bharat
अंग्रेजी=angrezi अंग्रेज=angrez दुनिया=duniya वातावरण=vatavaran व्यवस्था=vyavastha
व्यवस्थित=vyavasthit व्यक्ति=vyakti व्यापार=vyapar व्यापारी=vyapari विश्वास=vishwas
कृपया=kripya प्रधानमंत्री=pradhanmantri राष्ट्रपति=rashtrapati दिल्ली=Delhi
मुंबई=Mumbai कोलकाता=Kolkata चेन्नई=Chennai बेंगलुरु=Bengaluru पाकिस्तान=Pakistan
भगवान=bhagwan स्वास्थ्य=swasthya स्वयं=swayam स्वतंत्र=swatantra स्वतंत्रता=swatantrata
ज्योति=jyoti राज्य=rajya राज्यों=rajyon सुबह=subah पता=pata सदा=sada मदद=madad गलत=galat
लोगों=logon लोग=log शायद=shayad रुपए=rupaye रुपये=rupaye पैसे=paise मुझे=mujhe
तुझे=tujhe जनवरी=January फरवरी=February मार्च=March अप्रैल=April मई=May जून=June
जुलाई=July अगस्त=August सितंबर=September अक्टूबर=October अक्तूबर=October नवंबर=November
दिसंबर=December अस्पताल=aspatal शादी=shaadi उम्र=umar बारे=baare सारे=saare
सारी=saari सारा=saara आसपास=aaspaas गई=gayi गईं=gayin नई=nayi सर=sir इंतजार=intezar जरूरी=zaroori
जरूरत=zaroorat सूर्य=surya जंजीर=zanjeer ॐ=om
''';

/// English words as speech recognition writes them in Devanagari, without
/// nukta. Plural endings (ों, ें) are handled in roman.dart.
const englishWords = '''
क्लिक=click बॉक्स=box अकाउंट=account एकाउंट=account टाइप=type बटन=button बटंस=buttons
पैनल=panel टुटोरियल=tutorial ट्यूटोरियल=tutorial ट्युटोरियल=tutorial टूटोरियल=tutorial
टूटरियल=tutorial स्लाइड=slide स्लाइड्स=slides फाइल=file फाइल्स=files विंडो=window
बिंडो=window सॉफ्टवेयर=software सॉफ्ट्वेर=software सॉफ्टवेर=software हार्डवेयर=hardware
फोल्डर=folder फोल्डर्स=folders ओपन=open रेडियो=radio पेज=page साइट=site एंटर=enter
सोर्स=source नोट=note नोट्स=notes मेल=mail मेल्स=mails ईमेल=email इमेल=email स्क्रीन=screen
टेस्ट=test सेटिंग=setting सेटिंग्स=settings स्पेस=space फीडबैक=feedback इंटरनेट=internet
शो=show मिशन=mission सेव=save आइकन=icon लिनक्स=Linux डॉट=dot टीम=team टीमें=teams
टेक्स्ट=text टेक्स=text साइज=size फिल्टर=filter फिल्टर्स=filters फील्ड=field फिल्ड=field
वर्षन=version वर्जन=version डेस्कटॉप=desktop देस्क्टॉप=desktop टर्मिनल=terminal हाइफन=hyphen
टू=to डायग्राम=diagram मैसेज=message मैसेजेस=messages डिफॉल्ट=default कीज=keys 
कीबोर्ड=keyboard ऑप्शन=option ऑप्शन्स=options आप्शन=option आप्शन्स=options कॉपी=copy
प्रिंट=print प्रिंटर=printer ड्रैग=drag ड्रॉप=drop स्क्रोल=scroll स्क्रॉल=scroll डायलॉग=dialog
डियालोग=dialog मोड=mode टी=T डिजाइन=design स्कोर=score एंड=and लाइट=light लाइटें=lights
लिंक=link लिंक्स=links प्रोजेक्ट=project प्रोजेक्ट्स=projects ऑनलाइन=online आनलाइन=online
ऑफलाइन=offline कट=cut कॉलम=column डिलीट=delete जावा=Java वेब=web एडिट=edit एडिटर=editor
प्रेफरेंस=preference प्रेफरेंसेस=preferences चूज=choose बैकग्राउंड=background
बैक्राउंड=background कलर=colour रेफरेंस=reference रिफरेंस=reference शिफ्ट=shift फ्रॉम=from
फॉन्ट=font फॉन्ट्स=fonts ड्रॉपडाउन=dropdown कमांड=command कमांड्स=commands एरो=arrow
स्पोकन=spoken स्पोकेन=spoken थंडरबर्ड=Thunderbird इनबॉक्स=inbox यूजर=user यूजर्स=users
मैनुअल=manual मैन्यूअल=manual ड्रॉइंग=drawing कैनवस=canvas कैन्वस=canvas स्प्रिंग=spring
डिनर=dinner लंच=lunch ब्रेकफास्ट=breakfast ब्रेड=bread प्रोटीन=protein प्रोटिन=protein
ब्रिटिश=British टॉक=talk चैनल=channel कार्बन=carbon मोटर=motor साइकिल=cycle साइकल=cycle
बाइक=bike टैक्सी=taxi पिक्चर=picture कॉस्ट्यूम=costume फिल्म=film फिल्में=films
प्रोडक्शन=production न्यू=new स्टील=steel साउंड=sound प्लेस=place इंटरफेस=interface
रिकॉर्ड=record रिकॉर्डिंग=recording रिकॉर्डर=recorder ऑपरेटिंग=operating ऑपरेटर=operator
सिस्टम=system सिस्टम्स=systems केमिकल=chemical कंट्रोल=control अल्ट=Alt जूम=zoom
कंप्यूटर=computer कम्प्यूटर=computer लैपटॉप=laptop मोबाइल=mobile फोन=phone फोन्स=phones
स्मार्टफोन=smartphone टेलीफोन=telephone नंबर=number नम्बर=number कॉल=call कॉल्स=calls
मीटिंग=meeting मीटिंग्स=meetings ऑफिस=office बॉस=boss मैनेजर=manager कंपनी=company
कम्पनी=company बिजनेस=business बिजनस=business मार्केट=market मार्केटिंग=marketing 
सेल्स=sales कस्टमर=customer कस्टमर्स=customers क्लाइंट=client प्रोडक्ट=product
प्रोडक्ट्स=products सर्विस=service सर्विसेज=services प्लान=plan प्लानिंग=planning बजट=budget
पेमेंट=payment बैंक=bank बैंक्स=banks लोन=loan कार्ड=card क्रेडिट=credit डेबिट=debit चेक=check
कैश=cash टैक्स=tax बिल=bill प्राइस=price रेट=rate डॉलर=dollar परसेंट=percent 
डॉक्टर=doctor डॉक्टर्स=doctors हॉस्पिटल=hospital नर्स=nurse पेशेंट=patient
मेडिकल=medical मेडिसिन=medicine टेबलेट=tablet वायरस=virus वैक्सीन=vaccine स्कूल=school
स्कूल्स=schools कॉलेज=college यूनिवर्सिटी=university क्लास=class क्लासेस=classes टीचर=teacher
टीचर्स=teachers स्टूडेंट=student स्टूडेंट्स=students एग्जाम=exam कोर्स=course सब्जेक्ट=subject
मैथ=maths मैथ्स=maths साइंस=science इंग्लिश=English इंजीनियर=engineer इंजीनियरिंग=engineering
डिग्री=degree सर्टिफिकेट=certificate रिजल्ट=result बुक=book बुक्स=books पेपर=paper पेन=pen
टेबल=table चेयर=chair रूम=room होटल=hotel होटल्स=hotels रेस्टोरेंट=restaurant किचन=kitchen
बाथरूम=bathroom टॉयलेट=toilet बिल्डिंग=building फ्लोर=floor लिफ्ट=lift रोड=road ट्रैफिक=traffic
ट्रेन=train बसें=buses कार=car ट्रक=truck प्लेन=plane फ्लाइट=flight एयरपोर्ट=airport
स्टेशन=station टिकट=ticket टिकटें=tickets पुलिस=police कोर्ट=court केस=case लॉ=law जज=judge
मिनिस्टर=minister गवर्नमेंट=government पार्टी=party इलेक्शन=election वोट=vote न्यूज=news
मीडिया=media टीवी=TV वीडियो=video वीडियोज=videos विडियो=video ऑडियो=audio फोटो=photo कैमरा=camera
म्यूजिक=music मूवी=movie गेम=game गेम्स=games क्रिकेट=cricket मैच=match प्लेयर=player
कोच=coach स्पोर्ट्स=sports फैमिली=family फ्रेंड=friend फ्रेंड्स=friends पापा=papa मम्मी=mummy
अंकल=uncle आंटी=aunty मैडम=madam मिस्टर=Mister बेबी=baby हैलो=hello हेलो=hello
हाय=hi बाय=bye ओके=OK थैंक=thank थैंक्स=thanks यू=you सॉरी=sorry प्लीज=please वेलकम=welcome
यस=yes नो=no गुड=good मॉर्निंग=morning नाइट=night बैड=bad बेस्ट=best बेटर=better नेक्स्ट=next
लास्ट=last फर्स्ट=first सेकंड=second सेकेंड=second मिनट=minute मिनट्स=minutes टाइम=time डेट=date
वीक=week मंथ=month ईयर=year इयर=year संडे=Sunday मंडे=Monday ट्यूजडे=Tuesday वेडनेसडे=Wednesday
थर्सडे=Thursday फ्राइडे=Friday सैटरडे=Saturday वीकेंड=weekend प्रॉब्लम=problem प्रॉब्लम्स=problems
सॉल्यूशन=solution क्वेश्चन=question आंसर=answer आइडिया=idea आईडिया=idea पॉइंट=point
पॉइंट्स=points पॉइन्ट=point लेवल=level ग्रुप=group ग्रुप्स=groups मेंबर=member मेंबर्स=members
लिस्ट=list रिपोर्ट=report डाटा=data डेटा=data इन्फॉर्मेशन=information इंफॉर्मेशन=information
डॉक्यूमेंट=document डॉक्यूमेंट्स=documents फॉर्म=form फॉर्मेट=format साइन=sign सिग्नेचर=signature
पासवर्ड=password लॉगिन=login लॉग=log एप=app ऐप=app ऐप्स=apps एप्लीकेशन=application
एप्लिकेशन=application वेबसाइट=website गूगल=Google यूट्यूब=YouTube फेसबुक=Facebook
व्हाट्सएप=WhatsApp व्हाट्सऐप=WhatsApp वॉट्सऐप=WhatsApp इंस्टाग्राम=Instagram ट्विटर=Twitter
डाउनलोड=download अपलोड=upload अपडेट=update इंस्टॉल=install इंस्टॉलेशन=installation रन=run
स्टार्ट=start स्टॉप=stop एंड्रॉइड=Android विंडोज=Windows सर्वर=server नेटवर्क=network वाईफाई=WiFi
वाइफाइ=WiFi ब्लूटूथ=Bluetooth बैटरी=battery चार्ज=charge चार्जर=charger माउस=mouse टैब=tab
टैब्स=tabs मेनू=menu मेन्यू=menu टूल=tool टूल्स=tools टूलबार=toolbar कोड=code कोडिंग=coding
प्रोग्राम=program प्रोग्रामिंग=programming फंक्शन=function वैल्यू=value लाइन=line लाइन्स=lines
वर्ड=word वर्ड्स=words पैराग्राफ=paragraph टाइटल=title इमेज=image इमेजेस=images ऑब्जेक्ट=object
सिलेक्ट=select सेलेक्ट=select क्रिएट=create इंसर्ट=insert ऐड=add एड=add रिमूव=remove चेंज=change
चेंजेस=changes पेस्ट=paste क्लोज=close स्टेप=step स्टेप्स=steps प्रोसेस=process ट्राई=try
यूज=use वर्क=work वर्किंग=working जॉब=job इंटरव्यू=interview टारगेट=target परफॉर्मेंस=performance
क्वालिटी=quality मशीन=machine मशीनें=machines फैक्ट्री=factory इंजन=engine गैस=gas पेट्रोल=petrol
डीजल=diesel पावर=power एनर्जी=energy इलेक्ट्रिक=electric मीटर=metre किलोमीटर=kilometre
सेंटीमीटर=centimetre किलोग्राम=kilogram लीटर=litre डिग्रियां=degrees टेम्परेचर=temperature
टेंपरेचर=temperature वर्ल्ड=world इंटरनेशनल=international नेशनल=national इंडिया=India
इंडियन=Indian अमेरिका=America अमेरिकन=American अमेरिकी=Ameriki यूरोप=Europe चाइना=China
लंदन=London साउथ=South नॉर्थ=North ईस्ट=East वेस्ट=West सिटी=city एरिया=area पार्क=park
हाउस=house होम=home शॉप=shop शॉपिंग=shopping मॉल=mall ऑर्डर=order डिलीवरी=delivery
पैकेट=packet बॉटल=bottle कप=cup प्लेट=plate चॉकलेट=chocolate कॉफी=coffee केक=cake
बिस्किट=biscuit पिज्जा=pizza डाइट=diet जिम=gym हेल्थ=health फिट=fit स्ट्रेस=stress
टेंशन=tension सीरियस=serious इंपॉर्टेंट=important इम्पोर्टेन्ट=important स्पेशल=special
नॉर्मल=normal सिंपल=simple ईजी=easy फ्री=free फुल=full हाफ=half सेम=same अलार्म=alarm
इवेंट=event पोस्ट=post शेयर=share लाइक=like कमेंट=comment कमेंट्स=comments सब्सक्राइब=subscribe
फॉलो=follow लाइव=live स्ट्रक्चर=structure उबन्टू=Ubuntu उबंटू=Ubuntu सपोर्ट=support
कनेक्ट=connect कनेक्शन=connection एक्सेस=access कंफर्म=confirm कन्फर्म=confirm कैंसल=cancel
कैंसिल=cancel बुकिंग=booking डिस्कस=discuss डिस्कशन=discussion डिसीजन=decision सजेशन=suggestion
एग्जांपल=example एग्जाम्पल=example बेसिक=basic एडवांस=advance ऑटोमेटिक=automatic रिमोट=remote
ट्रेनिंग=training टेक्नोलॉजी=technology रिसर्च=research यूनिट=unit सेक्शन=section पार्ट=part
पीपल=people
सर्च=search डबल=double सीडी=CD ओवर=over होल्डर=holder कस्टम=custom एनिमेशन=animation
इफेक्ट=effect इफेक्ट्स=effects स्विच=switch व्यू=view आउट=out वर्शन=version टेलीविजन=television
टेलिवीजन=television टुटॉरियल=tutorial रिफ्रेंस=reference कंटेंट=content कंटेंट्स=contents नेट=net
अपडेट्स=updates टेम्पलेट=template टैंपलेट=template टैंपलेट्स=templates डायलोग=dialog ओप्शन=option
प्रॉपर्टी=property सेविंग=saving बेग्राउंड=background प्राइमेट=primate क्रिसमस=Christmas ईस्टर=Easter
''';

/// Beginnings of words with a "z" sound. Speech recognition often leaves out the
/// dot that tells ज़ (z) from ज (j).
const zWords = [
  'जरूर',
  'जरुर',
  'जमीन',
  'जमान',
  'जिंदग',
  'जिंदा',
  'जिन्दग',
  'जिम्मे',
  'जिद', //
  'जोर', 'जबरदस्त', 'जहर', 'नजर', 'नजदीक', 'मजा', 'मजे', 'मजेदार', 'मजबूत',
  'मजदूर', 'मंजिल', 'बाजार', 'आवाज', 'चीज', 'रोज', 'गुजर', 'हजार', 'इज्जत',
  'अंदाज', 'नाराज', 'कागज', 'दरवाज', 'सब्जी', 'सब्जि', 'तेज', 'वजन', 'बुजुर्ग',
  'इजाजत', 'आजाद', 'ताजा', 'ताजी', 'अजीज', 'जुबान', 'जबान', 'जेवर',
];

/// Beginnings of words where फ is "ph". Elsewhere it is nearly always "f".
const phWords = [
  'फिर', 'फल', 'फूल', 'फूट', 'फैल', 'फेंक', 'फेर', 'फट', 'फाड', 'फंस', 'फुल', //
  'फिसल', 'फोड',
];
